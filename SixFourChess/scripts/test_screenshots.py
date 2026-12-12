"""Small synthetic fixtures for the capture and composition safeguards."""

import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from screenshots import (
    PROJECT, RAW_NAMES, SIZES, STORE_NAMES, attachments, check_destination, settings,
    stage, validate, validate_current,
)
from PIL import Image


class ScreenshotTests(unittest.TestCase):
    size = (12, 24)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.raw = self.root / "screenshots_export"
        self.populate(self.raw, RAW_NAMES)

    def populate(self, directory, names):
        for index, name in enumerate(sorted(names)):
            path = directory / name
            path.parent.mkdir(parents=True, exist_ok=True)
            Image.new("RGB", self.size, (index, 20, 40)).save(path)

    def test_native_profiles_are_separate(self):
        for profile, size in SIZES.items():
            with patch.dict(os.environ, {"SCREENSHOT_SIZE": profile, "SCREENSHOT_ROOT": ""}):
                root = PROJECT if profile == "1284x2778" else PROJECT / f"screenshots_{profile}"
                self.assertEqual(settings(), (size, root / "screenshots_export", root / "screenshots_store_ready"))
        for profile in ("1206x2622", "999x999"):
            with patch.dict(os.environ, {"SCREENSHOT_SIZE": profile, "SCREENSHOT_ROOT": str(PROJECT)}):
                with self.assertRaises(SystemExit):
                    settings()

    def test_manifest_ignores_diagnostics_but_rejects_bad_captures(self):
        items = [{"suggestedHumanReadableName": "Screenshot_0_system.png"}]
        for name in sorted(RAW_NAMES):
            items.append({"suggestedHumanReadableName": f"{Path(name).stem}_0_id.png", "exportedFileName": name})

        def parse(entries):
            (self.raw / "manifest.json").write_text(json.dumps([{"attachments": entries}]))
            return attachments(self.raw)

        self.assertEqual(set(parse(items)), RAW_NAMES)
        self.assertEqual(len(RAW_NAMES), 15)
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            parse(items + [items[-1]])
        with self.assertRaisesRegex(ValueError, "Missing"):
            parse(items[:-1])
        with self.assertRaisesRegex(ValueError, "Unexpected"):
            parse(items + [{"suggestedHumanReadableName": "it_06_Extra.png"}])
        with self.assertRaisesRegex(ValueError, "Invalid attachment"):
            parse(items[:-1] + [dict(items[-1], exportedFileName="../other.png")])

    def test_extra_or_missing_raw_file(self):
        extra = self.raw / "extra.PNG"
        extra.touch()
        with self.assertRaisesRegex(ValueError, "Unexpected"):
            validate(self.raw, self.size)
        extra.unlink()
        (self.raw / "en_01_GameBoard.png").unlink()
        with self.assertRaisesRegex(ValueError, "Missing"):
            validate(self.raw, self.size)

    def test_mixed_dimensions_corrupt_and_duplicate_pixels(self):
        path = self.raw / "en_01_GameBoard.png"
        Image.new("RGB", (10, 20)).save(path)
        with self.assertRaisesRegex(ValueError, "Expected"):
            validate(self.raw, self.size)
        path.write_bytes(path.read_bytes()[:-1])
        with self.assertRaisesRegex(ValueError, "Invalid PNG"):
            validate(self.raw, self.size)
        with Image.open(self.raw / "fr_01_GameBoard.png") as original:
            original.save(path, compress_level=0)
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            validate(self.raw, self.size)

    def test_store_requires_rgb_and_no_transparency(self):
        store = self.root / "screenshots_store_ready"
        self.populate(store, STORE_NAMES)
        validate(store, self.size, store=True)
        path = store / "en/en_01_GameBoard_store.png"
        for mode, options in (("RGBA", {}), ("RGB", {"transparency": (1, 2, 3)})):
            Image.new(mode, self.size).save(path, **options)
            with self.assertRaisesRegex(ValueError, "opaque RGB"):
                validate(store, self.size, store=True)

    def test_failed_composition_leaves_detectably_stale_store(self):
        store = self.root / "screenshots_store_ready"
        self.populate(store, STORE_NAMES)

        def render(path, size):
            return Image.open(path)

        validate_current(self.raw, store, self.size, render)
        Image.new("RGB", self.size, "yellow").save(self.raw / "fr_05_Replay.png")
        with self.assertRaisesRegex(ValueError, "Missing"):
            with stage(store, self.size, store=True):
                pass
        with self.assertRaisesRegex(ValueError, "Stale Store screenshot: fr/fr_05_Replay_store.png"):
            validate_current(self.raw, store, self.size, render)

    def test_custom_root_refuses_replacement_with_another_profile(self):
        original_size = self.size
        env = {"SCREENSHOT_ROOT": str(self.root), "SCREENSHOT_SIZE": "13x26"}
        with patch.dict(os.environ, env), patch.dict(SIZES, {"13x26": (13, 26)}):
            self.size, raw, _ = settings()
        with self.assertRaisesRegex(ValueError, "another profile"):
            check_destination(raw, RAW_NAMES, self.size)
        with self.assertRaisesRegex(ValueError, "another profile"):
            with stage(raw, self.size) as work:
                self.populate(work, RAW_NAMES)
        validate(raw, original_size)

    def test_failed_stage_and_foreign_files_leave_destination_untouched(self):
        first = self.raw / "en_01_GameBoard.png"
        original = first.read_bytes()
        with self.assertRaisesRegex(ValueError, "Missing"):
            with stage(self.raw, self.size) as work:
                (work / first.name).write_bytes(b"partial")
        self.assertEqual(first.read_bytes(), original)
        unrelated = self.raw / "notes.txt"
        unrelated.write_text("keep")
        with self.assertRaisesRegex(ValueError, "Unexpected"):
            with stage(self.raw, self.size) as work:
                self.populate(work, RAW_NAMES)
        self.assertEqual(unrelated.read_text(), "keep")
        self.assertEqual(first.read_bytes(), original)

    def test_publish_replaces_the_whole_set(self):
        first = self.raw / "en_01_GameBoard.png"
        Image.new("RGB", self.size, "yellow").save(first)
        original = first.read_bytes()
        with stage(self.raw, self.size) as work:
            self.populate(work, RAW_NAMES)
        validate(self.raw, self.size)
        self.assertNotEqual(first.read_bytes(), original)
        self.assertEqual(list(self.root.iterdir()), [self.raw])

    def test_failed_rename_restores_previous_output(self):
        first = self.raw / "en_01_GameBoard.png"
        Image.new("RGB", self.size, "yellow").save(first)
        original = first.read_bytes()
        rename = Path.rename

        def fail_publish(path, destination):
            if path.name == self.raw.name and destination == self.raw:
                raise OSError("publication failed")
            return rename(path, destination)

        with patch.object(Path, "rename", fail_publish):
            with self.assertRaisesRegex(OSError, "publication failed"):
                with stage(self.raw, self.size) as work:
                    self.populate(work, RAW_NAMES)
        self.assertEqual(first.read_bytes(), original)
        self.assertEqual(list(self.root.iterdir()), [self.raw])


if __name__ == "__main__":
    unittest.main()

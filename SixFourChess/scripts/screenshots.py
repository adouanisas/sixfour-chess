"""Validate and publish one complete set of native SixFour screenshots."""

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

if sys.version_info < (3, 9):
    raise SystemExit(f"Use Python 3.9 or newer. PYTHON currently selects {sys.executable}.")

try:
    from PIL import Image, __version__ as pillow_version
    if not hasattr(Image, "Resampling"):
        raise ImportError("Pillow 9.1 or newer is required")
except ImportError as error:
    raise SystemExit(
        f"{sys.executable} requires Pillow with Image.Resampling ({error}).\n"
        "Run python3 -m venv .venv && .venv/bin/python -m pip install Pillow==13.0.0\n"
        "Then set PYTHON=.venv/bin/python or unset PYTHON."
    ) from error

PROJECT = Path(__file__).resolve().parent.parent
SIZES = {"1284x2778": (1284, 2778), "1206x2622": (1206, 2622), "1179x2556": (1179, 2556)}
LANGUAGES = ("en", "fr", "it")
SCENES = ("01_GameBoard", "02_HintSystem", "03_Settings", "04_PlayedGames", "05_Replay")
RAW_NAMES = {f"{lang}_{scene}.png" for lang in LANGUAGES for scene in SCENES}
STORE_FOR_RAW = {name: f"{name[:2]}/{name[:-4]}_store.png" for name in RAW_NAMES}
STORE_NAMES = set(STORE_FOR_RAW.values())


def settings():
    profile = os.environ.get("SCREENSHOT_SIZE", "1284x2778")
    if profile not in SIZES:
        raise SystemExit(f"Unsupported SCREENSHOT_SIZE {profile!r}. Choose from {', '.join(SIZES)}.")
    default = PROJECT if profile == "1284x2778" else PROJECT / f"screenshots_{profile}"
    root = Path(os.environ.get("SCREENSHOT_ROOT") or default).expanduser().resolve()
    if profile != "1284x2778" and root == PROJECT:
        raise SystemExit("Use a separate SCREENSHOT_ROOT for Dynamic Island captures.")
    print(f"Python {sys.executable}, Pillow {pillow_version}, {profile} in {root}")
    return SIZES[profile], root / "screenshots_export", root / "screenshots_store_ready"


def check_files(directory, names, *, complete=True):
    """Refuse extra files, subdirectories or links before reading or replacing a set."""
    if directory.is_symlink() or not directory.is_dir():
        raise ValueError(f"Expected a regular directory: {directory}")
    allowed_dirs = {str(Path(name).parent) for name in names}
    found = set()
    for path in directory.rglob("*"):
        relative = path.relative_to(directory).as_posix()
        if path.is_symlink():
            raise ValueError(f"Unexpected symlink: {path}")
        if path.is_dir() and relative in allowed_dirs:
            continue
        if not path.is_file() or relative not in names:
            raise ValueError(f"Unexpected file or directory: {path}")
        found.add(relative)
    if complete and names - found:
        raise ValueError(f"Missing screenshots in {directory}: {sorted(names - found)}")
    return found


def check_destination(directory, names, size):
    """Avoid replacing a different native profile, including in a custom output root."""
    if not directory.exists() and not directory.is_symlink():
        return
    for name in check_files(directory, names, complete=False):
        with Image.open(directory / name, formats=["PNG"]) as image:
            if image.size != size:
                raise ValueError(
                    f"{directory / name} belongs to another profile ({image.size}, expected {size}). "
                    "Choose a separate SCREENSHOT_ROOT."
                )


def validate(directory, size, *, store=False):
    names = STORE_NAMES if store else RAW_NAMES
    check_files(directory, names)
    seen = {}
    for name in sorted(names):
        path = directory / name
        try:
            # Pillow's verify() stops before reading the final IEND checksum.
            with path.open("rb") as stream:
                stream.seek(-12, os.SEEK_END)
                if stream.read() != b"\x00\x00\x00\x00IEND\xaeB\x60\x82":
                    raise ValueError("Invalid PNG end marker")
            with Image.open(path, formats=["PNG"]) as image:
                if image.size != size:
                    raise ValueError(f"Expected {size}, got {image.size}")
                if store and (image.mode != "RGB" or "transparency" in image.info):
                    raise ValueError("Expected an opaque RGB PNG")
                image.verify()  # Check the PNG chunk checksums before decoding.
            with Image.open(path, formats=["PNG"]) as image:
                if image.is_animated:
                    raise ValueError("Expected a single frame")
                image.load()
                digest = hashlib.sha256(image.convert("RGB").tobytes()).digest()
        except (OSError, SyntaxError, ValueError) as error:
            raise ValueError(f"{path}: {error}") from error
        if digest in seen:
            raise ValueError(f"Duplicate screenshot content: {seen[digest]} and {name}")
        seen[digest] = name
    print(f"Verified {len(names)} PNGs in {directory}")
    return seen


def validate_current(raw, store, size, render):
    """Recreate each expected image in memory, without modifying the delivered PNGs."""
    validate(raw, size)
    delivered = validate(store, size, store=True)
    for name in sorted(RAW_NAMES):
        with render(raw / name, size) as expected:
            digest = hashlib.sha256(expected.tobytes()).digest()
        if delivered.get(digest) != STORE_FOR_RAW[name]:
            raise ValueError(f"Stale Store screenshot: {STORE_FOR_RAW[name]}. Run ./compose_store_screenshots.sh.")
    print("All Store screenshots match the current captures and composition.")


def attachments(source):
    captures = {}
    for test in json.loads((source / "manifest.json").read_text()):
        for item in test.get("attachments", []):
            # XCTest appends _0_<identifier> to named attachments. Ignore system diagnostics.
            suggested = item.get("suggestedHumanReadableName") or ""
            name = suggested.split("_0_", 1)[0].removesuffix(".png")
            if not re.match(r"^[a-zA-Z]{2}_\d+_", name):
                continue
            filename = name + ".png"
            if filename not in RAW_NAMES:
                raise ValueError(f"Unexpected screenshot: {name}")
            if filename in captures:
                raise ValueError(f"Duplicate screenshot: {name}")
            path = source / item["exportedFileName"]
            if path.parent != source or path.is_symlink() or not path.is_file():
                raise ValueError(f"Invalid attachment for {name}: {path}")
            captures[filename] = path
    if RAW_NAMES - captures.keys():
        raise ValueError(f"Missing screenshots: {sorted(RAW_NAMES - captures.keys())}")
    return captures


@contextmanager
def stage(directory, size, *, store=False):
    """Build and check a sibling directory, then swap complete directories with rollback."""
    directory.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=directory.parent, prefix=".sixfour-") as tmp:
        staged = Path(tmp) / directory.name
        staged.mkdir()
        yield staged
        validate(staged, size, store=store)
        # Keep the backup outside auto-cleanup in case even the rollback fails.
        previous = None
        if directory.exists() or directory.is_symlink():
            check_destination(directory, STORE_NAMES if store else RAW_NAMES, size)
            previous = directory.rename(Path(tmp).with_suffix(".previous"))
        try:
            staged.rename(directory)
        except BaseException:
            if previous is not None:
                previous.rename(directory)
            raise
        if previous is not None:
            shutil.rmtree(previous)
    print(f"Published {directory}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("preflight")
    commands.add_parser("validate")
    commands.add_parser("export").add_argument("attachments", type=Path)
    args = parser.parse_args()
    size, raw, store = settings()
    if args.command == "export":
        captures = attachments(args.attachments)
        with stage(raw, size) as output:
            for name, path in captures.items():
                shutil.copyfile(path, output / name)
    elif args.command == "validate":
        from compose_store_screenshots import render
        validate_current(raw, store, size, render)
    else:
        check_destination(raw, RAW_NAMES, size)
        check_destination(store, STORE_NAMES, size)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        raise SystemExit(f"Screenshot error: {error}") from error

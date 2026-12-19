"""Exercise the lint CLI with real Git diffs and Xcode's swift-format."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().with_name("lint.py")


class LintTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        shutil.copy(SCRIPT.parents[2] / ".swift-format", self.root)
        self.git("init", "-q")
        self.source = self.root / "Existing file.swift"
        self.source.write_text("let old=1\nlet value = 2\nlet end = 3\n")
        self.git("add", ".")
        self.commit()

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.root, check=True)

    def commit(self):
        self.git("-c", "user.name=Lint", "-c", "user.email=lint@example.invalid",
                 "commit", "-qm", "Fixture", "--no-gpg-sign")

    def lint(self, *args, status=0):
        result = subprocess.run([sys.executable, SCRIPT, *args], cwd=self.root,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        return result.stdout if "--preview" in args else result.stderr

    def test_existing_warning_and_deletion_are_ignored(self):
        self.source.write_text("let old=1\nlet value = 4\n")
        self.assertEqual(self.lint(), "")
        self.assertIn("[Spacing]", self.lint("--all", status=1))

    def test_multiple_hunks_staged_and_unstaged(self):
        self.source.write_text("let old=1\nlet value=4\nlet end = 3\n")
        self.git("add", ".")
        self.source.write_text("let old=1\nlet value=4\nlet end = 3\nlet x = try! f()\n")
        errors = self.lint(status=1)
        self.assertNotIn("Existing file.swift:1:", errors)
        self.assertIn("Existing file.swift:2:", errors)
        self.assertIn("[NeverUseForceTry]", errors)

    def test_committed_change_against_base(self):
        self.source.write_text("let old=1\nlet value = optional!\nlet end = 3\n")
        self.git("add", ".")
        self.commit()
        self.assertEqual(self.lint(), "")
        self.assertIn("[NeverForceUnwrap]", self.lint("--base", "HEAD^", status=1))

    def test_new_and_ignored_files(self):
        (self.root / ".gitignore").write_text("DerivedData/\n")
        (self.root / "DerivedData").mkdir()
        (self.root / "DerivedData/Generated.swift").write_text("let a=1\n")
        self.assertEqual(self.lint(), "")
        new = self.root / "New test.swift"
        new.write_text("let a=1\n")
        self.assertIn(new.name, self.lint(status=1))
        self.git("add", new.name)
        self.assertIn(new.name, self.lint(status=1))

    def test_import_sorting_is_identical_before_and_after_staging(self):
        new = self.root / "New file.swift"
        original = "import Foundation\nimport Combine\n\nlet a = 1\n"
        new.write_text(original)
        preview = self.lint("--preview")
        self.assertIn("+import Combine", preview)
        self.git("add", new.name)
        self.assertEqual(self.lint("--preview"), preview)
        self.assertEqual(new.read_text(), original)
        self.lint("--fix")
        self.assertEqual(new.read_text(), "import Combine\nimport Foundation\n\nlet a = 1\n")
        index = subprocess.check_output(["git", "show", ":" + new.name], cwd=self.root)
        self.assertEqual(index.decode(), original)
        self.assertEqual(self.lint(), "")

    def test_committed_rename_formats_whole_file_against_base(self):
        self.source.write_text("import Foundation\nimport Combine\n\nlet a = 1\n")
        self.git("add", self.source.name)
        self.commit()
        renamed = self.root / "Renamed file.swift"
        self.git("mv", self.source.name, renamed.name)
        self.commit()
        self.assertEqual(self.lint("--preview"), "")
        self.assertIn("[OrderedImports]", self.lint("--base", "HEAD^", status=1))
        self.lint("--base", "HEAD^", "--fix")
        self.assertEqual(renamed.read_text(), "import Combine\nimport Foundation\n\nlet a = 1\n")
        self.assertEqual(self.lint("--base", "HEAD^"), "")

    def test_missing_base_fails_even_with_clean_tree(self):
        self.lint("--base", "missing-revision", status=2)
        self.lint("--base", "", status=2)

    def test_full_audit_cannot_write(self):
        before = self.source.read_bytes()
        self.lint("--all", "--fix", status=2)
        self.assertEqual(self.source.read_bytes(), before)

    def test_new_file_is_formatted_without_following_symlinks(self):
        new = self.root / "File.swift"
        new.write_text("let a=1\n")
        target = self.root / "ignored.txt"
        target.write_text("let b=2\n")
        (self.root / "Link.swift").symlink_to(target)
        self.lint("--fix")
        self.assertEqual(new.read_text(), "let a = 1\n")
        self.assertEqual(target.read_text(), "let b=2\n")

    def test_preview_and_fix_preserve_untouched_lines_and_index(self):
        before = "let old=1\nlet value=4\nlet end = 3\n"
        self.source.write_text(before)
        self.git("add", ".")
        self.assertIn("+let value = 4", self.lint("--preview"))
        self.assertEqual(self.source.read_text(), before)
        self.lint("--fix")
        self.assertEqual(self.source.read_text(), before.replace("value=4", "value = 4"))
        index = subprocess.check_output(["git", "show", ":" + self.source.name], cwd=self.root)
        self.assertEqual(index.decode(), before)
        self.assertEqual(self.lint("--preview"), "")
        self.assertEqual(self.lint(), "")

    def test_deletion_only_does_not_format_remaining_code(self):
        self.source.write_text("let old=1\n")
        self.lint("--fix")
        self.assertEqual(self.source.read_text(), "let old=1\n")

    def test_failed_format_does_not_write_other_files(self):
        new = self.root / "A.swift"
        new.write_text("let a=1\n")
        self.source.write_text("let broken =\n")
        self.lint("--fix", status=2)
        self.assertEqual(new.read_text(), "let a=1\n")

    def test_invalid_source_fails(self):
        self.source.write_text("let broken =\n")
        self.assertIn("error:", self.lint(status=2))


if __name__ == "__main__":
    unittest.main()

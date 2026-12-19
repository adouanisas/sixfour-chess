"""Lint new and edited Swift lines against a Git revision, or audit the entire tree."""

import argparse
import difflib
import os
from pathlib import Path
import re
import subprocess
import sys


def git(*args):
    return subprocess.check_output(["git", *args])


def paths(*args):
    return {os.fsdecode(p) for p in git(*args, "-z", "--", "*.swift").split(b"\0") if p}


def changed_lines(base, path):
    # swift-format can report warnings outside a requested --lines range.
    # Ask Git for the new side of each hunk, without parsing quoted filenames.
    diff = git("--literal-pathspecs", "diff", "--no-ext-diff", "--no-textconv",
               "--no-renames", "--no-color", "--text", "-U0", "--inter-hunk-context=0",
               base, "--", path)
    for start, count in re.findall(rb"^@@ -[0-9,]+ \+(\d+)(?:,(\d+))? @@", diff, re.M):
        if count != b"0":
            yield range(int(start), int(start) + int(count or 1))


def targets(base):
    whole_files = paths("ls-files", "--others", "--exclude-standard")
    modified = set()
    if base is None:
        whole_files.update(paths("ls-files", "--cached"))
    else:
        # With renames disabled, a rename's destination is an addition. Even a
        # full range of --lines skips file-wide rules such as import sorting.
        diff = ("diff", "--name-only", "--no-renames")
        whole_files.update(paths(*diff, "--diff-filter=A", base))
        modified = paths(*diff, "--diff-filter=ad", base)

    selected = {}
    for path in sorted(modified | whole_files):
        file = Path(path)
        if file.is_symlink() or not file.is_file():
            continue
        selected[path] = None if path in whole_files else list(changed_lines(base, path))
    return selected


def lint(selected):
    if not selected:
        print("No Swift files to lint.")
        return 0
    result = subprocess.run(
        ["xcrun", "swift-format", "lint", "--configuration", ".swift-format",
         "--no-color-diagnostics", "--parallel", "--", *selected],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
    )
    if result.returncode:
        # Never filter syntax errors or tool failures.
        sys.stderr.write(result.stdout)
        return 2

    failures = 0
    for message in result.stdout.splitlines():
        match = re.match(r"^(.+?):(\d+):\d+: warning: ", message)
        if match and match[1] in selected:
            ranges = selected[match[1]]
            if ranges is not None and not any(int(match[2]) in r for r in ranges):
                continue
        # Unexpected diagnostics must stay visible and fail the check.
        print(message, file=sys.stderr)
        failures += 1
    print(f"Swift lint checked {len(selected)} file(s), {failures} finding(s).")
    return int(failures > 0)


def format_changes(selected, write):
    edits = {}
    for path, ranges in selected.items():
        if ranges == []:
            continue
        command = ["xcrun", "swift-format", "format", "--configuration", ".swift-format"]
        for lines in ranges or []:
            command.extend(["--lines", f"{lines.start}:{lines.stop - 1}"])
        file = Path(path)
        source = file.read_bytes()
        formatted = subprocess.check_output(command + ["--assume-filename", path, "-"], input=source)
        if source == formatted:
            continue
        before = source.decode().splitlines(keepends=True)
        after = formatted.decode().splitlines(keepends=True)
        if ranges:
            # Some rules (e.g. import sorting) may reach outside the selection.
            for op, start, end, _, _ in difflib.SequenceMatcher(None, before, after, autojunk=False).get_opcodes():
                if op != "equal" and not any(r.start <= start + 1 and end < r.stop for r in ranges):
                    sys.exit(f"{path}: formatting would affect unchanged lines. Please edit manually.")
        sys.stdout.writelines(difflib.unified_diff(before, after, f"a/{path}", f"b/{path}"))
        edits[file] = (source, formatted)

    if write:
        for file, (source, formatted) in edits.items():
            if file.is_symlink() or file.read_bytes() != source:
                sys.exit(f"{file} changed while formatting. Please retry.")
            file.write_bytes(formatted)
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", help="compare working tree with this commit (default HEAD)")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--all", action="store_true", help="audit all Swift lines, including existing issues")
    mode.add_argument("--preview", action="store_true", help="show proposed formatting changes")
    mode.add_argument("--fix", action="store_true", help="apply formatting to changed lines locally")
    args = parser.parse_args()
    if args.all and args.base is not None:
        parser.error("--all cannot be combined with --base")
    os.chdir(os.fsdecode(git("rev-parse", "--show-toplevel")).rstrip("\n"))
    base = None
    if not args.all:
        revision = "HEAD" if args.base is None else args.base
        base = git("rev-parse", "--verify", "--end-of-options", revision + "^{commit}").decode().strip()
    selected = targets(base)
    if args.preview or args.fix:
        return format_changes(selected, args.fix)
    return lint(selected)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Swift lint failed: {error}", file=sys.stderr)
        sys.exit(2)

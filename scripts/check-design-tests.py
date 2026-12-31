#!/usr/bin/env python3
"""Every test file that a page in design/ names must exist.

A page is a .md or .tsv file git tracks under design/. A name is `test-*.R` or
`helper-*.R`, with or without a path. A path counts from the package root or
from the page; without one, any tracked file of that name will do.
design/test-refactor-spec.md is left out: it is the record of the old suite.

Usage: check-design-tests.py [--self-test]. Exit status 1 when a name is dead.
"""
import posixpath
import re
import subprocess
import sys

LEFT_OUT = {"design/test-refactor-spec.md"}
NAME = re.compile(r"(?<![\w*-])((?:[\w.-]+/)*)((?:test|helper)-[\w-]+\.R)\b")


def dead_names(text, tracked, page="design/x.md"):
    """The (line number, name) pairs of `text` that no tracked file has."""
    bare = {path.rsplit("/", 1)[-1] for path in tracked}
    dead = []
    for number, line in enumerate(text.splitlines(), 1):
        for folder, name in NAME.findall(line):
            path = folder + name
            beside = posixpath.join(posixpath.dirname(page), path)
            if folder:
                found = any(posixpath.normpath(p) in tracked
                            for p in (path, beside))
            else:
                found = name in bare
            if not found:
                dead.append((number, path))
    return dead


def self_test():
    tracked = {"tests/testthat/test-a.R", "tools/ci/test-b.R"}
    text = "`test-a.R`, tests/testthat/test-a.R\ntools/ci/test-b.R test-b.R"
    assert dead_names(text, tracked) == []
    text = "x\n`test-gone.R`, tests/testthat/test-b.R (helper-c.R)"
    assert dead_names(text, tracked) == [
        (2, "test-gone.R"), (2, "tests/testthat/test-b.R"), (2, "helper-c.R")]
    text = ("./tests/testthat/test-a.R [a](../tests/testthat/test-a.R) "
            "[b](../tests/no/test-a.R)")
    assert dead_names(text, tracked) == [(1, "../tests/no/test-a.R")]
    assert dead_names("test-*.R, a-test-x.R, test-a", tracked) == []


def main():
    if sys.argv[1:] == ["--self-test"]:
        self_test()
        return 0
    out = subprocess.run(["git", "ls-files", "-z"], check=True,
                         capture_output=True, text=True).stdout
    tracked = {path for path in out.split("\0") if path}
    pages = sorted(path for path in tracked if path.startswith("design/")
                   and path.endswith((".md", ".tsv")) and path not in LEFT_OUT)
    bad = 0
    for page in pages:
        with open(page, encoding="utf-8") as file:
            for number, name in dead_names(file.read(), tracked, page):
                print(f"{page}:{number}: no such test file: {name}")
                bad = 1
    if bad:
        print("Name the test that holds the case now, or say that none does.")
    return bad


if __name__ == "__main__":
    sys.exit(main())

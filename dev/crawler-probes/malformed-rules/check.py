#!/usr/bin/env python3
"""Check the malformed-rule probe files against each other (ROBO-wzackqlq).

Usage: check.py [DIR]   (DIR defaults to this file's folder)

It reads robots/*.txt, pages.tsv, page.html and home.html. It does not run a
matcher, so it says nothing about the prediction columns beyond their values
for the control pages. Exit 0 when all is well, 1 with one line per problem.
The plan is design/crawler-malformed-rule-probes.md.
"""

import re
import sys
from pathlib import Path

HEADER = [
    "User-agent: OAI-SearchBot",
    "User-agent: GPTBot",
    "User-agent: ClaudeBot",
    "User-agent: Claude-User",
    "User-agent: *",
]
CONTROL = "Disallow: /p/"

# The malformed or misplaced lines each body is there to ask about. The bytes
# are the question, so a correction to one of them is an error.
AT_STAKE = {
    "c1-rule-before-group": ["Disallow: /t/"],
    "c2a-joined-rules": ["Disallow: /t1/ Disallow: /t2/"],
    "c2b-joined-agent": ["User-agent: * Disallow: /t/", "Disallow: /u/"],
    "c3-misspelled-disallow": [
        "Disalow: /t1/",
        "Dissallow: /t2/",
        "Diasllow: /t3/",
        "DisallowAITraining: /t4/",
    ],
    "c4-disallow-no-colon": ["Disallow /t/"],
    "c5a-misspelled-agent": ["Useragent: Other", "Disallow: /t/"],
    "c5b-agent-no-colon": ["User-agent Other", "Disallow: /t/"],
    "c6a-longer-allow": ["Disallow: /s/", "Allow /s/t/"],
    "c6b-tie-allow-first": ["Allow /t/", "Disallow: /t/"],
    "c6c-tie-disallow-first": ["Disallow: /t/", "Allow /t/"],
}
# Cells that ask about `*` alone, so they have no stacked header.
STAR_ONLY = {"c2b-joined-agent"}

COLUMNS = ["cell", "path", "role", "rule", "google", "bing", "yandex", "rfc9309"]
ENGINES = COLUMNS[4:]
DECISIONS = {"allowed", "blocked", "to run"}
CONTROL_DECISION = {"blocked": "blocked", "open": "allowed"}

CORRECT_RULE = re.compile(r"(Allow|Disallow): (/[a-z0-9/]*)")
PLACEHOLDERS = {
    "page.html": ["{{HOST}}", "{{PATH}}"],
    "home.html": ["{{HOST}}", "{{LINKS}}"],
}


def check_bytes(name, data):
    """Problems with a file's bytes: ASCII, LF, no stray blanks, one last LF."""
    problems = []
    if any(byte > 0x7F for byte in data):
        problems.append(f"{name}: non-ASCII byte")
    if b"\r" in data:
        problems.append(f"{name}: CR")
    if any(line.endswith((b" ", b"\t")) for line in data.split(b"\n")):
        problems.append(f"{name}: blank at a line end")
    if not data.endswith(b"\n") or data.endswith(b"\n\n"):
        problems.append(f"{name}: does not end in exactly one newline")
    return problems


def correct_rules(lines):
    """(kind, path) of every correctly written rule line."""
    matches = (CORRECT_RULE.fullmatch(line) for line in lines)
    return [match.groups() for match in matches if match]


def covering(lines, path, kind):
    """The correct rules of one kind whose path is a prefix of `path`."""
    return [
        f"{k}: {p}" for k, p in correct_rules(lines) if k == kind and path.startswith(p)
    ]


def follows(lines, wanted):
    """Whether `wanted` stands in `lines` as one unbroken run."""
    size = len(wanted)
    return any(lines[i : i + size] == wanted for i in range(len(lines) - size + 1))


def check_body(cell, lines):
    name = f"robots/{cell}.txt"
    problems = []
    if lines.count(CONTROL) != 1:
        problems.append(f"{name}: needs the line '{CONTROL}' exactly once")
    if cell not in STAR_ONLY and not follows(lines, HEADER):
        problems.append(f"{name}: lacks the stacked User-agent header")
    if cell == "c1-rule-before-group" and lines[:1] != AT_STAKE[cell]:
        problems.append(f"{name}: the rule at stake is not the first line")
    for line in AT_STAKE[cell]:
        if ":" not in line and line.replace(" ", ": ", 1) in lines:
            problems.append(
                f"{name}: '{line}' has a colon; its missing colon is the point"
            )
        elif line not in lines:
            problems.append(f"{name}: lacks the line at stake '{line}'")
    return problems


def check_tie_pair(bodies):
    """c6b and c6c hold the same lines, but for the order of the tied two."""
    first, second = "c6b-tie-allow-first", "c6c-tie-disallow-first"
    if first not in bodies or second not in bodies:
        return []
    pair = AT_STAKE[first]
    if not follows(bodies[first], pair):
        return [f"{first}: the tied lines are not '{pair[0]}' then '{pair[1]}'"]
    swapped = list(bodies[first])
    at = swapped.index(pair[0])
    swapped[at : at + 2] = reversed(pair)
    if swapped != bodies[second]:
        return [f"{first} and {second}: must differ in the order of the tied lines only"]
    return []


def read_pages(text):
    """The rows of pages.tsv as dicts, and the problems in its shape."""
    header, *rows = [line.split("\t") for line in text.splitlines()] or [[]]
    if header != COLUMNS:
        return [], [f"pages.tsv: columns are {header}, not {COLUMNS}"]
    problems = [
        f"pages.tsv line {number}: {len(row)} fields, not {len(COLUMNS)}"
        for number, row in enumerate(rows, start=2)
        if len(row) != len(COLUMNS)
    ]
    return [dict(zip(COLUMNS, r)) for r in rows if len(r) == len(COLUMNS)], problems


def check_page(page, lines):
    """Problems with one row of pages.tsv against its body."""
    where = f"pages.tsv {page['cell']} {page['path']}"
    role, path = page["role"], page["path"]
    problems = []
    if role not in ("test", "blocked", "open"):
        return [f"{where}: unknown role '{role}'"]
    for engine in ENGINES:
        if page[engine] not in DECISIONS:
            problems.append(f"{where}: unknown {engine} value '{page[engine]}'")
        elif role != "test" and page[engine] != CONTROL_DECISION[role]:
            problems.append(f"{where}: {engine} must be '{CONTROL_DECISION[role]}'")
    if role == "open":
        rules = covering(lines, path, "Disallow") + covering(lines, path, "Allow")
        if rules:
            problems.append(f"{where}: the open page is covered by '{rules[0]}'")
        if page["rule"] != "none":
            problems.append(f"{where}: an open page has the rule 'none'")
        return problems
    if page["rule"] not in lines:
        problems.append(f"{where}: its rule '{page['rule']}' is not in the body")
    if role == "blocked":
        if page["rule"] not in covering(lines, path, "Disallow"):
            problems.append(f"{where}: its rule does not block it")
        if covering(lines, path, "Allow"):
            problems.append(f"{where}: a correct Allow covers the blocked page")
    else:
        named = re.findall(r"/[a-z0-9/]+/", "\n".join(AT_STAKE[page["cell"]]))
        if not any(path.startswith(prefix) for prefix in named):
            problems.append(f"{where}: no line at stake names the test page")
    return problems


def check_pages(pages, bodies):
    problems = []
    for cell in sorted({page["cell"] for page in pages} - set(bodies)):
        problems.append(f"pages.tsv: {cell} has no body")
    for cell, lines in bodies.items():
        own = [page for page in pages if page["cell"] == cell]
        for role in ("test", "blocked", "open"):
            if not any(page["role"] == role for page in own):
                problems.append(f"pages.tsv: {cell} has no {role} page")
        paths = [page["path"] for page in own]
        if len(paths) != len(set(paths)):
            problems.append(f"pages.tsv: {cell} lists a path twice")
        for page in own:
            problems += check_page(page, lines)
    return problems


def check(root):
    """Every problem found under `root`."""
    problems = []
    texts = {}
    for name in ["pages.tsv", *PLACEHOLDERS]:
        file = root / name
        if not file.is_file():
            problems.append(f"{name}: missing")
            continue
        data = file.read_bytes()
        problems += check_bytes(name, data)
        texts[name] = data.decode("ascii", "replace")
    for name, wanted in PLACEHOLDERS.items():
        for mark in wanted:
            if name in texts and mark not in texts[name]:
                problems.append(f"{name}: lacks {mark}")
        if name in texts and "robots.txt test" not in texts[name]:
            problems.append(f"{name}: does not say it is a robots.txt test")

    bodies = {}
    for file in sorted((root / "robots").glob("*.txt")):
        data = file.read_bytes()
        problems += check_bytes(f"robots/{file.name}", data)
        if file.stem not in AT_STAKE:
            problems.append(f"robots/{file.name}: not a known cell")
            continue
        bodies[file.stem] = data.decode("ascii", "replace").splitlines()
        problems += check_body(file.stem, bodies[file.stem])
    for cell in AT_STAKE:
        if cell not in bodies:
            problems.append(f"robots/{cell}.txt: missing")
    problems += check_tie_pair(bodies)

    if "pages.tsv" in texts:
        pages, shape = read_pages(texts["pages.tsv"])
        problems += shape + check_pages(pages, bodies)
    return problems, len(bodies)


def main():
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent
    problems, count = check(root)
    for problem in problems:
        print(f"FAIL {problem}")
    if problems:
        return 1
    print(f"ok: {count} bodies, pages.tsv and both templates agree")
    return 0


if __name__ == "__main__":
    sys.exit(main())

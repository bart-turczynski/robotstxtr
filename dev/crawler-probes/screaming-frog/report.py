"""Compare a server log with the expected answers.

    python3 report.py rules googlebot log.jsonl      # one line per target, then the score per reader
    python3 report.py fetch googlebot log.jsonl      # one line per robots.txt case

A page in the log was allowed. A page that is not in the log counts as refused only if Screaming Frog's
own export, beside the log, says "Blocked by robots.txt"; otherwise it is "unclear". `line` is the rule
the app names, `google_line` the line Google's matcher decides by.
"""

import csv
import json
import pathlib
import sys
import urllib.parse
from collections import Counter, defaultdict

from cases import table

READERS = ("google", "rfc9309", "bing", "yandex", "commons", "commons_prefix")


def read_log(path):
    seen = defaultdict(list)
    with open(path, encoding="utf-8") as f:
        for line in f:
            row = json.loads(line)
            seen[row["case"]].append(row)
    return seen


def read_exports(folder):
    """What the app told its user: status and matched line of each address."""
    told = {}
    for name in ("response_codes_all.csv", "response_codes_blocked_by_robots_txt.csv"):
        path = pathlib.Path(folder) / name
        if path.exists():
            with open(path, encoding="utf-8-sig") as f:
                for row in csv.DictReader(f):
                    # The app shows /%C3%A9/ as /é/; every other escape stays as it was.
                    address = "".join(ch if ch.isascii() else urllib.parse.quote(ch) for ch in row["Address"])
                    told.setdefault(address, {}).update(row)
    return told


def verdict(case, target, paths, told):
    """allow, disallow or unclear, from the log and the export together."""
    row = told.get(f"http://127.0.0.1:{case['port']}{target}", {})
    blocked = row.get("Status") == "Blocked by robots.txt"
    if target in paths:
        return "unclear" if blocked else "allow", row
    return "disallow" if blocked else "unclear", row


def is_robots(row):
    return row["path"] == "/robots.txt" or row["path"].startswith("/hop-")


def rules_report(agent, seen, told):
    expected = {}
    with open(pathlib.Path(__file__).with_name("expected.tsv"), encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            if row["crawler"] == agent:
                expected[row["case"], row["target"]] = row
    hits, total = Counter(), 0
    print("case", "target", "seen", *READERS, "google_line", "line", sep="\t")
    for c in table(agent):
        if c["set"] != "rules":
            continue
        paths = {r["path"] for r in seen[c["id"]]}
        if not any(is_robots(r) for r in seen[c["id"]]):
            print(c["id"], "robots.txt was never requested: no answer", sep="\t")
            continue
        for t in c["targets"]:
            got, row = verdict(c, t, paths, told)
            total += 1
            answers = [expected[c["id"], t][r] for r in READERS]
            hits.update(r for r, a in zip(READERS, answers) if a == got)
            print(c["id"], t, got, *(a if a == got else a.upper() for a in answers),
                  expected[c["id"], t]["google_line"], row.get("Matched Robots.txt Line", "-"), sep="\t")
    print("agree", f"of {total}", "", *(hits[r] for r in READERS), sep="\t")


def fetch_report(agent, seen, told):
    print("case", "robots_requests", "waited_s", "pages", "blocked", "unclear", "google", sep="\t")
    for c in table(agent):
        if c["set"] == "fetch":
            rows = seen[c["id"]]
            asked = Counter(r["path"] for r in rows if is_robots(r) and "client_left_after" not in r)
            left = [str(r["client_left_after"]) for r in rows if "client_left_after" in r]
            paths = {r["path"] for r in rows}
            if not rows and not told:
                continue
            by = defaultdict(list)
            for t in c["targets"]:
                by[verdict(c, t, paths, told)[0]].append(t)
            count = " ".join(f"{p}x{n}" for p, n in asked.items())
            groups = (" ".join(by[k]) or "none" for k in ("allow", "disallow", "unclear"))
            print(c["id"], count or "none", " ".join(left) or "-", *groups, c["google"], sep="\t")


if __name__ == "__main__":
    kind, name, log = sys.argv[1:]
    exports = read_exports(pathlib.Path(log).parent)
    {"rules": rules_report, "fetch": fetch_report}[kind](name, read_log(log), exports)

"""break.py HERE SET LIMITS CLAIMS URLS: damages one answer at a time and checks that the judge names it. SET is a run.sh folder,
LIMITS and CLAIMS the folders of limits.py and claims.py, URLS holds u.tsv, node.tsv and ours.tsv. Every judge is first run on
undamaged answers, where it must be silent."""
import collections
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

here, case_set, limits, claims, urls = map(os.path.abspath, sys.argv[1:6])
failed = 0


def judge(what, d):
    if what == "compare":
        run = subprocess.run([sys.executable, here + "/compare.py", d, d + "/answers", d + "/report.json"], capture_output=True, text=True)
    elif what == "limits":
        run = subprocess.run([sys.executable, here + "/limits.py", "judge", d], capture_output=True, text=True)
    elif what == "claims":
        run = subprocess.run([sys.executable, here + "/claims.py", "judge", d], capture_output=True, text=True)
    else:
        run = subprocess.run([sys.executable, here + "/urls_compare.py"] + [f"{d}/{f}.tsv" for f in ("u", "node", "ours")], capture_output=True, text=True)
    return run.returncode, run.stdout + run.stderr


def damage(what, source, file, change, expect):
    global failed
    with tempfile.TemporaryDirectory(dir=".") as t:
        d = t + "/d"
        shutil.copytree(source, d)
        if file:
            rows = [l.split("\t") for l in open(f"{d}/{file}", encoding="utf-8").read().split("\n")[:-1]]
            done = change(rows)
            assert done is not None, "nothing to damage: " + expect
            with open(f"{d}/{file}", "w", encoding="utf-8") as f:
                f.writelines("\t".join(r) + "\n" for r in done)
        code, said = judge(what, d)
    # The kind must be named with a count of its own, or be the reason for the stop.
    ok = (code == 0 and not re.search(expect, said)) if not file else re.search(expect, said) is not None
    failed += not ok
    print("ok  " if ok else "FAIL", what, file or "untouched", "->", expect, "" if ok else (code, said[-400:]))


def cell(column, new, where=lambda r: True):
    def change(rows):
        for r in rows:
            if where(r):
                r[column] = new(r[column]) if callable(new) else new
                return rows
    return change


flip = lambda v: {"0": "1", "1": "0", "allow": "disallow", "disallow": "allow", "TRUE": "FALSE", "FALSE": "TRUE"}[v]
plain = lambda column: lambda r: r[column] in ("0", "1", "allow", "disallow")
S, A = case_set, "answers/"
code, said = judge("compare", S)
print("ok  " if code == 0 else "FAIL", "compare untouched"); failed += code != 0
damage("compare", S, A + "ours.tsv", cell(1, flip, plain(1)), r"(?m)^1 google v1 decision$")
damage("compare", S, A + "ours.tsv", cell(1, "NA:NA:NA"), r"(?m)^1 google v1 decision$")
damage("compare", S, A + "ours.tsv", cell(2, "99"), r"(?m)^1 google v1 line$")
damage("compare", S, A + "ours.tsv", cell(3, flip, plain(3)), r"(?m)^1 google text decision$")
damage("compare", S, A + "ours.tsv", cell(4, "99", lambda r: r[4] != "-"), r"(?m)^1 google text line$")
damage("compare", S, A + "ours.tsv", cell(5, flip, plain(5)), r"(?m)^1 rfc9309 decision$")
damage("compare", S, A + "ours.tsv", lambda rows: [r[:7] + ["required"] + r[8:] for r in rows], r"(?m)^\d+ rfc9309 basis required but a reading differs$")
damage("compare", S, A + "ours.tsv", lambda rows: rows[:-1], "ours: .* not one for each")
damage("compare", S, A + "ours.tsv", lambda rows: [rows[1], rows[0]] + rows[2:], "ours: .* not one for each")
damage("compare", S, A + "ours.tsv", lambda rows: [rows[0][:-1]] + rows[1:], "another number of fields")
damage("compare", S, A + "google.tsv", cell(1, "?"), "google: odd answer")
damage("compare", S, A + "protego.tsv", cell(1, ""), "protego: odd answers")
damage("compare", S, A + "r-spiderbar.tsv", lambda rows: rows[1:], "r-spiderbar: .* not one for each")
damage("compare", S, A + "ours-lines.tsv", lambda rows: rows[:0] + [r for i, r in enumerate(rows) if i != next(j for j, x in enumerate(rows) if x[2] == "disallow")], r"(?m)^1 google lines$")
damage("compare", S, A + "ours-lines.tsv", cell(4, lambda v: v + "61", lambda r: r[2] == "disallow"), r"(?m)^1 google lines$")
damage("limits", limits, None, None, "differs|Traceback")
damage("limits", limits, "ours.tsv", cell(1, flip, plain(1)), "1 google v1 differs")
damage("limits", limits, "ours.tsv", cell(3, flip, plain(3)), "1 google text differs")
damage("limits", limits, "ours.tsv", cell(5, flip, plain(5)), "1 rfc9309 differs")
damage("limits", limits, "ours.tsv", lambda rows: [r[:7] + ["required"] + r[8:] for r in rows], "rfc9309 basis over the limit differs")
damage("limits", limits, "ours.tsv", lambda rows: rows[1:], "a missing answer")
damage("claims", claims, None, None, "WRONG|Traceback")
damage("claims", claims, "ai.tsv", cell(3, flip, lambda r: r[1] == "GPTBot"), "1 WRONG AI report")
damage("claims", claims, "ask-google.tsv", lambda rows: rows[1:], "AssertionError")


def false_claims(rows):
    """Each claim is moved to the other codes' question by turning Google's answer on the shortened body around."""
    for r in rows:
        if re.search(r"\|c\d+$", r[0]):
            r[1] = flip(r[1])
    return rows


for code in sorted({r.split("\t")[2] for r in open(claims + "/claims.tsv", encoding="utf-8")}):
    if any(re.search(rf"(?m)^\d+ asked {code}$", x) for x in [judge("claims", claims)[1]]):
        damage("claims", claims, "ask-google.tsv", false_claims, "WRONG " + code)
damage("urls", urls, None, None, "another origin|refuses|rfc3986 form|Traceback")
known = lambda kind: int((re.search(rf"(?m)^(\d+) {kind}$", judge("urls", urls)[1]) or [0, 0])[1])
at = {k: known(k) for k in ("whatwg form", "flag TRUE but the two decisions say otherwise", "flag FALSE but the two decisions say otherwise")}
hexed = lambda s: "x" + s.encode().hex()
is_set = lambda c: lambda r: r[c] != "NA"
damage("urls", urls, "ours.tsv", cell(1, hexed("https://other.example/robots.txt"), is_set(1)), r"(?m)^1 key is another origin$")
damage("urls", urls, "node.tsv", cell(1, "null", lambda r, k=iter(range(10 ** 9)): json.loads(r[1]) is not None and r[0] in {x.split("\t")[0] for x in open(urls + "/ours.tsv") if x.split("\t")[1] != "NA"}), r"(?m)^1 key for a URL that WHATWG refuses$")
damage("urls", urls, "ours.tsv", cell(2, lambda v: v + "61", is_set(1)), r"(?m)^1 rfc3986 form$")
damage("urls", urls, "ours.tsv", cell(3, lambda v: v + "61", lambda r: r[3] != "NA" and r[1] != "NA"), rf"(?m)^{at['whatwg form'] + 1} whatwg form$")
apart = {"TRUE": lambda r: r[6] == "FALSE" and r[1] != "NA", "FALSE": lambda r: r[6] == "TRUE" and r[4] != r[5]}
for said in ("TRUE", "FALSE"):
    damage("urls", urls, "ours.tsv", cell(6, flip, apart[said]), rf"(?m)^{at[f'flag {said} but the two decisions say otherwise'] + 1} flag {said} but the two decisions say otherwise$")
damage("urls", urls, "ours.tsv", lambda rows: rows[1:], "AssertionError")
print(failed, "judges missed the damage")
sys.exit(bool(failed))

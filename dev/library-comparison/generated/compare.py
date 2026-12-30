"""compare.py CASES_DIR ANSWERS_DIR REPORT: every answer against Google's parser (google) and the RFC (rfc9309). Stops at a missing answer."""
import base64
import collections
import json
import random
import re
import sys

import rfc

cases_dir, answers, report = sys.argv[1:4]
VOICES = ["stdlib", "protego", "robotspy", "temoto", "grobotstxt", "texting_robots", "robotstxt", "robotxt", "robots-parser",
          "crawler-commons", "spatie", "r-robotstxt", "r-spiderbar"]
rows = lambda f: [l.rstrip("\n").split("\t") for l in open(f, encoding="utf-8")]
bodies = {k: base64.b64decode(b) for k, b in rows(cases_dir + "/bodies.tsv")}
cases = [(k, b, base64.b64decode(u), t) for k, b, u, t in rows(cases_dir + "/cases.tsv")]
ids = [c[0] for c in cases]


def answers_of(name, width):
    got = rows(f"{answers}/{name}.tsv")
    if [g[0] for g in got] != ids:
        sys.exit(f"{name}: {len(got)} answers, not one for each of the {len(ids)} cases in order")
    if any(len(g) != width for g in got):
        sys.exit(f"{name}: a row with another number of fields")
    return got


google, ours = answers_of("google", 4), answers_of("ours", 9)
for g in google:
    if g[1] not in "01":
        sys.exit("google: odd answer")
voices = {v: [g[1] for g in answers_of(v, 2)] for v in VOICES}
for v, a in voices.items():
    odd = {x for x in a if x not in ("0", "1") and not x.startswith("E:")}
    if odd:
        sys.exit(f"{v}: odd answers {sorted(odd)[:3]}")
empty = {(b, line) for b, line, kind, _, value in rows(answers + "/google-lines.tsv") if kind in ("allow", "disallow") and not value}
found = collections.defaultdict(list)
count = collections.Counter()
rng = random.Random(1)
points = list(rfc.READINGS)
for n, (k, b, url, token) in enumerate(cases):
    o, g = ours[n], google[n]
    size = len(bodies[b]) + len(url)

    def note(kind, **more):
        count[kind] += 1
        found[kind].append((size, n, more))
    count["cases"] += 1
    # Google. The matcher reports a line for an empty rule; the package says that it reports none.
    if g[2] != "0" and (b, g[2]) in empty: g = [g[0], g[1], "0", g[3]]
    if o[1] != g[1]: note("google v1 decision", ref=g[1], got=o[1])
    if o[3] not in (g[1], "-"): note("google text decision", ref=g[1], got=o[3])
    for col, name in ((2, "v1"), (4, "text")):
        if o[col] != "-" and o[col] != ("NA" if g[2] == "0" else g[2]): note(f"google {name} line", ref=g[2], got=o[col])
    # RFC 9309
    allowed, line = rfc.decide(bodies[b], url, token)
    if o[5] != str(int(allowed)): note("rfc9309 decision", ref=int(allowed), got=o[5])
    count["basis " + o[7]] += 1
    if o[7] in ("required", "recommended"):
        for _ in range(12):
            x = dict(rfc.DOCUMENTED)
            for p in rng.sample(points, rng.choice([1, 1, 2, 3, 5, len(points)])):
                x[p] = rng.choice(rfc.READINGS[p])
            against = any((p, v) in rfc.AGAINST_A_SHOULD for p, v in x.items())
            if o[7] == "recommended" and against:
                continue
            count["readings tried"] += 1
            if str(int(rfc.decide(bodies[b], url, token, x)[0])) != o[5]:
                note("rfc9309 basis " + o[7] + " but a reading differs", got=o[5], reading={p: v for p, v in x.items() if v != rfc.DOCUMENTED[p]})
                break
    for v, a in voices.items():
        if a[n].startswith("E:"):
            count[f"{v} error {a[n]}"] += 1
            continue
        if a[n] != g[1]: count[f"{v} != google"] += 1
        if a[n] != o[5]:
            count[f"{v} != rfc9309"] += 1
            if o[7] == "required": note(f"required, but {v} differs", got=o[5], theirs=a[n])
    said = [a[n] for a in voices.values() if a[n] in ("0", "1")]
    if said and all(s != o[1] for s in said) and o[1] in "01": note("every library against google", got=o[1])
    if said and all(s != o[5] for s in said): note("every library against rfc9309 " + o[7], got=o[5])



def escaped(value):
    """MaybeEscapePattern of robots.cc: high bytes as %HH, escapes in upper case."""
    v, o, i = bytes.fromhex(value), b"", 0
    while i < len(v):
        if v[i] == 37 and re.fullmatch(rb"[0-9A-Fa-f]{2}", v[i + 1:i + 3]):
            o += v[i:i + 3].upper(); i += 3
        else:
            o += b"%%%02X" % v[i] if v[i] >= 128 else v[i:i + 1]; i += 1
    return o.hex()


lines = {}
for name in ("google-lines", "ours-lines"):
    lines[name] = collections.defaultdict(list)
    for b, *rest in rows(f"{answers}/{name}.tsv"):
        lines[name][b].append(tuple(rest))
    if set(lines[name]) != set(bodies):
        sys.exit(f"{name}: not every body")
for b, body in bodies.items():
    a, c = (sorted(set(lines[x][b]), key=lambda r: int(r[0])) for x in ("google-lines", "ours-lines"))
    seen = False
    # The package gives the bytes as written, Google hands an unknown line's value over escaped.
    c = [(*r[:3], escaped(r[3])) if r[1] == "unknown" else r for r in c]
    # The package leaves out a rule before the first User-agent line.
    first = min([int(r[0]) for r in a if r[1] == "user-agent"], default=10 ** 9)
    a = [r for r in a if not (r[1] in ("allow", "disallow") and int(r[0]) < first)]
    if a != c:
        count["google lines"] += 1
        found["google lines"].append((len(body), None, dict(body=body.decode("latin1"), google=[r for r in a if r not in c][:3], ours=[r for r in c if r not in a][:3])))
out = {"counts": dict(sorted(count.items())), "examples": {}}
for kind, hits in found.items():
    out["examples"][kind] = []
    for size, n, more in sorted(hits, key=lambda h: h[0])[:12]:
        if n is not None:
            k, b, url, token = cases[n]
            more = dict(body=bodies[b].decode("latin1"), url=url.decode("latin1"), token=token, line=ours[n][6], basis=ours[n][7], points=ours[n][8], google=google[n][1], **more)
        out["examples"][kind].append(more)
json.dump(out, open(report, "w"), indent=1, ensure_ascii=True)
for k, v in out["counts"].items():
    print(v, k)
bad = [k for k in out["examples"] if k.startswith(("google", "rfc9309"))]
sys.exit(1 if bad else 0)

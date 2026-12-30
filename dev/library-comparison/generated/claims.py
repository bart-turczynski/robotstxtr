"""claims.py make SEED COUNT DIR        bodies for the validator, with real crawler names
claims.py ask DIR                    for each claim that a line changes nothing: the body without it, and cases for Google's parser
claims.py judge DIR                  Google's answers on both bodies must be the same, and the AI report must be Google's answer"""
import base64
import collections
import json
import random
import re
import sys

b64 = lambda b: base64.b64encode(b).decode()
rows = lambda f: [l.rstrip("\n").split("\t") for l in open(f, encoding="utf-8")]
AGENTS = ["*", "*", "*", "Googlebot", "googlebot", "GPTBot", "ClaudeBot", "Claude-User", "OAI-SearchBot", "ChatGPT-User", "bingbot", "Yandex", "YandexBot", "Google-Extended", "GPTBot/1.0", "Googlebot-Image", "PerplexityBot", "CCBot", "Foo Bot"]
BITS = ["a", "b", "/", "/", "*", "a", "b", "?", "$", "a=b", "%7E", "~", "%2F", "%3c", "é", " ", "index.html", "&"]
# The line changes no decision of Google's. A rule becomes one that can't match, so that it still ends its group's list of names.
NOTHING = {"duplicate_rule": 0, "disallow_tied_by_allow": 0, "rule_missing_leading_slash": 0, "rule_inner_whitespace": 0, "user_agent_duplicate_in_group": 1, "unknown_directive": 1, "unsupported_directive": 1,
           "rule_outside_group": 1, "invalid_directive_order": 1, "malformed_line": 1}
mode = sys.argv[1]
if mode == "make":
    r = random.Random("claims" + sys.argv[2])
    pick, d = r.choice, sys.argv[4]
    with open(d + "/bodies.tsv", "w") as out:
        for k in range(int(sys.argv[3])):
            pool = ["/" + "".join(pick(BITS) for _ in range(r.randint(0, 4))) for _ in range(5)] + ["", "a", "/"]
            lines = []
            for _ in range(r.randint(1, 4)):
                for _ in range(pick([1, 1, 2, 3])):
                    lines.append(pick(["User-agent: ", "User-agent: ", "user-agent:", "Useragent: ", "User agent: "]) + pick(AGENTS))
                    if r.random() < 0.1: lines.append(pick(["Crawl-delay: 1", "", "# x", "Sitemap: https://example.com/s.xml", "Foo: x"]))
                for _ in range(r.randint(0, 5)):
                    lines.append(pick(["Allow: ", "Disallow: ", "Disallow: ", "Disalow: ", "Disallow ", "DISALLOW:"]) + pick(pool) + pick(["", "", "", "*", "$", " # x"]))
                    if r.random() < 0.08: lines.append(pick(["Crawl-delay: 1", "", "# x", "Foo: x", "Disavow: /a"]))
            if r.random() < 0.1: lines.insert(0, "Disallow: /a")
            out.write(f"{k}\t{b64((chr(10).join(lines) + chr(10)).encode())}\n")
    sys.exit()
d = sys.argv[2]
bodies = {k: base64.b64decode(b) for k, b in rows(d + "/bodies.tsv")}
claims = [c for c in rows(d + "/claims.tsv")]
ai = rows(d + "/ai.tsv")
TOKENS = ["Googlebot", "GPTBot", "ClaudeBot", "Foo", "NoBot"]
if mode == "ask":
    print(collections.Counter(c[2] for c in claims).most_common())
    with open(d + "/ask-bodies.tsv", "w") as out, open(d + "/ask-cases.tsv", "w") as cases:
        for k, b in bodies.items(): out.write(f"{k}\t{b64(b)}\n")
        for n, (k, line, code, _, _) in enumerate(claims):
            if code not in NOTHING or line == "NA": continue
            ls = bodies[k].decode().split("\n")
            old = ls[int(line) - 1]
            ls[int(line) - 1] = "" if NOTHING[code] else ("Allow: never" if re.match(r"(?i)\s*allow", old) else "Disallow: never")
            out.write(f"c{n}\t{b64(chr(10).join(ls).encode())}\n")
            paths = {"/", "/a", "/b", "/a/b", "/~", "/%7E"}
            for l in ls + [old]:
                v = re.split(r"[:\s]", l.split("#")[0], maxsplit=1)[-1].strip()
                if v.startswith("/"):
                    v = v.replace("é", "%C3%A9").replace(" ", "%20")
                    for fill in ("", "a", "/b"): paths |= {v.replace("*", fill).rstrip("$"), v.replace("*", fill).rstrip("$") + "?a=b", v.replace("*", fill)}
            for i, (p, t) in enumerate((p, t) for p in sorted(paths) for t in TOKENS):
                for body in (k, f"c{n}"): cases.write(f"{n}|{i}|{body}\t{body}\t{b64(('https://example.com' + p).encode())}\t{t}\n")
        for i, a in enumerate(ai): cases.write(f"ai|{i}\t{a[0]}\t{b64(('https://example.com' + a[2]).encode())}\t{a[1]}\n")
    sys.exit()
got = {g[0]: g[1:3] for g in rows(d + "/ask-google.tsv")}
asked = {c[0]: c for c in rows(d + "/ask-cases.tsv")}
assert set(got) == set(asked)
count, seen = collections.Counter(), collections.defaultdict(list)
pairs = collections.defaultdict(list)
for k in asked:
    if not k.startswith("ai"): pairs[k.rsplit("|", 1)[0]].append(k)
for p, (x, y) in pairs.items():
    n = int(p.split("|")[0]); code = claims[n][2]
    count["asked " + code] += 1
    if got[x][0] != got[y][0]:
        body = bodies[claims[n][0]]
        count["WRONG " + code] += 1
        seen[code].append((len(body), body.decode(), claims[n][1], base64.b64decode(asked[x][2]).decode(), asked[x][3], got[x][0], got[y][0], claims[n][4][:400]))
for i, a in enumerate(ai):
    if a[1] in ("ChatGPT-User", "GoogleAgent-URLContext"): continue
    count["asked AI report"] += 1
    if a[3] != ("allow" if got[f"ai|{i}"][0] == "1" else "disallow"):
        seen["AI report"].append((len(bodies[a[0]]), bodies[a[0]].decode(), a, got[f"ai|{i}"])); count["WRONG AI report"] += 1
for k, v in sorted(count.items()): print(v, k)
for k, v in seen.items():
    print("##", k, len(v))
    for x in sorted(v, key=lambda h: h[0])[:8]: print("  ", json.dumps(x[1:]))
sys.exit(bool(seen))

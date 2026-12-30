"""limits.py make SEED COUNT DIR / judge DIR: long lines and files near 512,000 bytes.

make   bodies.tsv, cases.tsv, and cut.tsv: the bytes that Google's documented window leaves (complete lines of the first 512,000
       bytes, one byte looked at past them), which Google's parser then reads
judge  Google's parser on the cut bytes against engine v1; on the whole bytes against allowed_by_robots_text(); rfc.py on the complete
       lines of the first 512,000 bytes against the rfc9309 matcher (RFC 9309, 2.5: at least 500 KiB)
"""
import base64
import random
import re
import sys

import rfc

LIMIT = 512000
b64 = lambda b: base64.b64encode(b).decode("ascii")


def google_window(body):
    if len(body) <= LIMIT or body[LIMIT:LIMIT + 1] in (b"\r", b"\n"):
        return body[:LIMIT]
    head = body[:LIMIT]
    return head[:max(head.rfind(b"\r"), head.rfind(b"\n")) + 1]


def rfc_window(body):
    if len(body) <= LIMIT:
        return body
    head = body[:LIMIT]
    return head[:max(head.rfind(b"\r"), head.rfind(b"\n")) + 1]


def long_line(r):
    """One rule whose line is about 16,663 bytes long, the most that Google's parser keeps."""
    size = r.randint(16650, 16680)
    head = r.choice([b"Disallow: /", b"Allow: /", b"Disallow:/", b"  Disallow : /"])
    tail = r.choice([b"b$", b"%C3%A9", "é".encode() * 3, b"zz", b" # x", b"$", b"%2f%2F", b"/a/b/c/d", b"\xff\xfe"])
    fill = r.choice([b"*", b" ", b"*a"])
    if fill == b" ":
        head, rest = head[:-1], b"/a" + tail
        line = head + b" " * (size - len(head) - len(rest)) + rest
    else:
        line = head + (fill * size)[:size - len(head) - len(tail)] + tail
    end = r.choice([b"\n", b"\r\n", b"\r"])
    return b"User-agent: *" + end + b"Disallow: /a/x" + end + b"Allow: /q" + end + line + r.choice([end, b""]) + r.choice([b"", b"Disallow: /q" + end])


def big_file(r):
    end = r.choice([b"\n", b"\n", b"\r\n", b"\r"])
    tail = [r.choice([b"Disallow: /", b"Allow: /", b"Disallow: /a", b"Allow: /a/b", b"User-agent: FooBot", b"User-agent: *", b"# x", b"", b"Disallow: /q$"]) for _ in range(r.randint(1, 5))]
    last = end.join(tail) + r.choice([end, b"", end + end])
    head = b"User-agent: *" + end + b"Disallow: /a" + end + r.choice([b"", b"User-agent: FooBot" + end + b"Allow: /a/b" + end])
    at = LIMIT + r.randint(-len(last) - 3, 3)       # where the tail starts
    gap = at - len(head)
    row = b"#" + b"f" * 78 + end
    fill = row * (gap // len(row) - 1)
    rest = gap - len(fill)
    return head + fill + b"#" * (rest - len(end)) + end + last


if sys.argv[1] == "make":
    r, out = random.Random(sys.argv[2]), sys.argv[4]
    with open(out + "/bodies.tsv", "w") as f, open(out + "/cut.tsv", "w") as c, open(out + "/cases.tsv", "w") as q:
        k = 0
        for b in range(int(sys.argv[3])):
            body = long_line(r) if b % 4 else big_file(r)
            f.write(f"{b}\t{b64(body)}\n")
            c.write(f"{b}\t{b64(google_window(body))}\n")
            for path in [b"/", b"/a", b"/a/b", b"/a/bb", b"/q", b"/abab%C3%A9", b"/ab", b"/zz", b"/a/a/b/c/d", b"/%2F%2F", b"/a%FF%FE", b"/a%EF%BF%BD"]:
                for token in ("FooBot", "BarBot"):
                    q.write(f"{k}\t{b}\t{b64(b'https://example.com' + path)}\t{token}\n")
                    k += 1
else:
    d = sys.argv[2]
    rows = lambda f: [l.rstrip("\n").split("\t") for l in open(f"{d}/{f}", encoding="utf-8")]
    bodies = {k: base64.b64decode(b) for k, b in rows("bodies.tsv")}
    cases, whole, cut, ours = rows("cases.tsv"), rows("google-whole.tsv"), rows("google-cut.tsv"), rows("ours.tsv")
    ids = [c[0] for c in cases]
    if not all([x[0] for x in y] == ids for y in (whole, cut, ours)):
        sys.exit("a missing answer")
    empty = {(b, line) for b, line, kind, _, value in rows("google-lines.tsv") if kind in ("allow", "disallow") and not value}
    windows = {k: rfc_window(v) for k, v in bodies.items()}
    bad = {}
    for (k, b, u, t), w, c, o in zip(cases, whole, cut, ours):
        allowed, line = rfc.decide(windows[b], base64.b64decode(u), t)
        at = lambda g: "NA" if g[2] == "0" or (b, g[2]) in empty else g[2]
        for name, want, got in (("google v1", (c[1], at(c)), (o[1], o[2])), ("google text", (w[1], at(w)), (o[3], o[4])),
                                ("rfc9309", str(int(allowed)), o[5]),
                                ("rfc9309 basis over the limit", len(bodies[b]) > LIMIT and o[7] == "required" and "parse_limit" or "", "")):
            if want != got:
                bad.setdefault(name, []).append((k, b, base64.b64decode(u), t, want, got, o[7:], len(bodies[b]), bodies[b][:60], bodies[b][-90:]))
    print(len(cases), "cases,", sum(len(v) > LIMIT for v in bodies.values()), "files over the limit,", len(bodies), "files;",
          sum(w[1] != c[1] for w, c in zip(whole, cut)), "cases where the window matters")
    for name, hits in bad.items():
        print(len(hits), name, "differs")
        for h in hits[:6]:
            print("  ", h)
    sys.exit(bool(bad))

"""urls_compare.py URLS NODE OURS: the package's origin key and WHATWG form against Node's URL, its rfc3986 form against the RFC's text."""
import base64
import collections
import json
import re
import sys

rows = lambda f: [l.rstrip("\n").split("\t") for l in open(f, encoding="utf-8")]
urls, node, ours = map(rows, sys.argv[1:4])
assert [u[0] for u in urls] == [n[0] for n in node] == [o[0] for o in ours]
un = lambda h: None if h == "NA" else bytes.fromhex(h[1:]).decode("utf-8")
seen, count = collections.defaultdict(list), collections.Counter()


def dots(path):
    """RFC 3986 section 5.2.4, step by step."""
    out = ""
    while path:
        if path.startswith("../"): path = path[3:]
        elif path.startswith("./"): path = path[2:]
        elif path.startswith("/./"): path = path[2:]
        elif path == "/.": path = "/"
        elif path.startswith("/../") or path == "/..":
            path = "/" + path[4:] if path != "/.." else "/"
            out = out[:out.rfind("/")] if "/" in out else ""
        elif path in (".", ".."): path = ""
        else:
            m = re.match(r"/?[^/]*", path).group()
            out, path = out + m, path[len(m):]
    return out


for (k, u), (_, n), o in zip(urls, node, ours):
    url, n = base64.b64decode(u).decode(), json.loads(n)
    key, rfc, what = un(o[1]), un(o[2]), un(o[3])
    count["urls"] += 1

    def note(kind, *more):
        count[kind] += 1
        seen[kind].append((len(url), url, *more))
    if key is not None:
        if n is None: note("key for a URL that WHATWG refuses", key)
        elif key != n["origin"] + "/robots.txt": note("key is another origin", key, n["origin"])
    elif n is not None:
        head = re.match(r"[^/?#]*(//)?[^/?#]*", url).group()
        why = ("tab or line end" if re.search(r"[\t\r\n]", url) else "backslash" if "\\" in re.split(r"[?#]", url)[0] else "; in the authority" if ";" in head
               else "no //" if not re.match(r"(?i)https?://", url) else "empty authority" if re.match(r"(?i)https?:///", url) else "@" if "@" in head else "other")
        count["no key: " + why] += 1
        if why in ("other", "@"): note("no key, " + why, n["origin"])
    if what is not None and n is not None and not re.search(r"[\t\r\n]", url):
        want = re.sub(r"^https?://[^/?#]*", "", n["href"].split("#")[0])  # href keeps an empty query, search does not
        got = re.sub(r"(?i)^https?://[^/?#]*", "", what)
        if got.split("#")[0] != want: note("whatwg form", what, n["href"], o[5], o[8])
    elif what is None and n is not None: note("no whatwg form", n["href"], o[8])
    m = re.match(r"(?s)(?i:https?)://([^/?#]*)([^?#]*)(\?[^#]*)?", url)
    if m and rfc is not None:
        want = dots(m[2]) + (m[3] or "")
        got = re.sub(r"(?s)(?i)^https?://[^/?#]*", "", rfc)
        if got != want: note("rfc3986 form", rfc, want, o[4], o[7])
    # A TRUE flag promises another decision, FALSE promises the same one.
    if o[4] in ("allow", "disallow") and o[5] in ("allow", "disallow") and o[6] in ("TRUE", "FALSE") and (o[4] != o[5]) != (o[6] == "TRUE") and not (n is None and o[6] == "TRUE"):  # a URL that WHATWG refuses is flagged too
        note("flag " + o[6] + " but the two decisions say otherwise", o[4], o[5], what)
    count["flag " + o[6]] += 1
for k, v in sorted(count.items()): print(v, k)
for k, v in seen.items():
    print("##", k, len(v))
    for x in sorted(v, key=lambda h: h[0])[:14]: print("  ", json.dumps(x[1:], ensure_ascii=True))

"""gen.py SET SEED BODIES OUT_DIR: writes bodies.tsv and cases.tsv (see voices/google.cc for the format).

clean  files that fit RFC 9309's grammar, few symbols, so that rules collide
odd    everything a file can get wrong: keys, separators, line ends, bytes, tokens, patterns
"""
import base64
import random
import sys

name, seed, count, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
r = random.Random(f"{name}{seed}")
pick = r.choice
b64 = lambda b: base64.b64encode(b).decode("ascii")
CLEAN = [b"a", b"b", b"/", b"*", b"a", b"/", b"?", b"=", b"%2F", b"%7E", b"~", b"%C3%A9", "é".encode(), b"-", b"&", b"A", b"index.html"]
ODD = CLEAN + [b"$", b"%2f", b"%61", b"%", b"%4", b"%zz", b"%24", b"%2A", b"%3c", b"<", b";", b":", b"%3B", b" ", b"\t", b"\\", b"\"", b"'", b"\xe9", b"\xff",
               b"\x7f", b"\x0b", b"\x01", b"\xc3", "日".encode(), b"index.htm", b"//", b"..", b".", b"%20", b"+", b"\xef\xbb\xbf", b"|", b"%25", b"$*", b"**", b"%C3%a9"]


def pattern(bits, low=0, high=5):
    return b"".join(pick(bits) for _ in range(r.randint(low, high)))


def url_path(bits, patterns):
    """Half of the paths come from a rule, so that rules match."""
    if patterns and r.random() < 0.65:
        p = pick(patterns).replace(b"**", b"*")
        p = b"".join(pattern(bits, 0, 2) if c == 42 else b"" if c == 36 and r.random() < 0.8 else bytes([c]) for c in p)
        p += pick([b"", b"", b"a", b"/", b"?", b"?a=b"])
    else:
        p = b"/" + pattern(bits)
    x = r.random()
    if x < 0.05: p = p.replace(b"%7E", b"~").replace(b"%2F", b"/")
    elif x < 0.1: p = p.replace(b"~", b"%7E")
    elif x < 0.13: p = p.swapcase()
    return (p if p.startswith(b"/") else b"/" + p).replace(b"\n", b"").replace(b"\r", b"").replace(b"#", b"")


def clean():
    end, lines, patterns = pick([b"\n", b"\n", b"\r\n", b"\r"]), [], []
    for _ in range(r.randint(1, 4)):
        for _ in range(pick([1, 1, 1, 2, 3])):
            lines.append(pick([b"User-agent: ", b"user-agent:", b"USER-AGENT : "]) + pick([b"FooBot", b"foobot", b"*", b"*", b"Foo", b"BarBot", b"FooBot-News"]))
        for _ in range(pick([0, 1, 2, 2, 3, 4])):
            p = b"/" + pattern(CLEAN)
            if r.random() < 0.15: p += b"$"
            if r.random() < 0.04: p = b""
            patterns.append(p)
            lines.append(pick([b"Allow: ", b"Disallow: ", b"Disallow: ", b" disallow :", b"ALLOW:\t"]) + p + pick([b"", b"", b"", b" ", b" # note", b"#x"]))
            if r.random() < 0.15: lines.append(pick([b"", b"# note", b"Sitemap: https://example.com/s.xml", b"Crawl-delay: 5", b"Foo: /a"]))
    return end.join(lines) + end, patterns, CLEAN


def odd():
    lines, patterns = [], []
    for _ in range(r.randint(1, 9)):
        x = r.random()
        if x < 0.36:
            key = pick([b"User-agent"] * 8 + [b"user agent", b"useragent", b"User-agents", b"User_agent", b"user-agen", b"User-agent foo", b"\xef\xbb\xbfUser-agent", b"User-agent\x00"])
            value = pick([b"FooBot"] * 5 + [b"*"] * 5 + [b"foobot", b"Foo", b"FooBot/1.0", b"FooBot 2", b"Foo Bot", b"*bot", b"* x", b"*\tx", b"", b"*foobot", b"FooBot*", b"FooBot,BarBot", b"BarBot", b"'FooBot'", b"FooB\xc3\xb6t", b"FooBot\x00x", b"FooBot\x0b", b"*\x0b", b"-FooBot"])
        elif x < 0.86:
            key = pick([b"Allow", b"Disallow", b"Disallow", b"allow", b"DISALLOW"] * 4 + [b"dissallow", b"dissalow", b"disalow", b"diasllow", b"disallaw", b"Dissalow", b"disallowed", b"disallow /", b"alow", b"allows", b"Allow\x00", b"Dis allow"])
            value = pattern(ODD) if r.random() < 0.15 else b"/" + pattern(ODD)
            if r.random() < 0.12: value += b"$"
            patterns.append(value.split(b"\x00")[0].split(b"#")[0].strip())
        else:
            key = pick([b"Sitemap", b"site-map", b"sitemap", b"sitemaps", b"Crawl-delay", b"Host", b"Noindex", b"Clean-param", b"", b"foo", b"#"])
            value = pick([b"https://example.com/s.xml", b"5", b"/a", b"", b"example.com", b"https://example.com/\xc3\xa9.xml"])
        line = pick([b""] * 8 + [b" ", b"\t", b"\x0b", b"\x0c", b"\xc2\xa0", b":"]) + key + pick([b":"] * 4 + [b": "] * 12 + [b" : ", b" ", b"\t", b"  ", b"::", b": \t", b"", b" = ", b":\x0b", b"  : "]) + value
        line += pick([b""] * 14 + [b" ", b"\t", b" # x", b"#x", b" #", b"\x00", b"\x0b", b"\xef\xbb\xbf", b" /a b"])
        lines.append(line + pick([b"\n"] * 16 + [b"\r\n", b"\r", b"\n\n", b"\r\r\n", b"\n\r", b"\r\n\r\n", b"\x0b", b"\x0c", b"\xe2\x80\xa8", b"\xc2\x85\n", b" \n \n"]))
    body = pick([b""] * 20 + [b"\xef\xbb\xbf", b"\xef\xbb\xbf\xef\xbb\xbf", b"\xef\xbb", b"\xef", b"\xff\xfe", b"\x00", b"\n", b"\xef\xbb\xbf\n"]) + b"".join(lines)
    return (body.rstrip(b"\r\n") if r.random() < 0.3 else body), patterns, ODD


with open(out + "/bodies.tsv", "w") as bodies, open(out + "/cases.tsv", "w") as cases:
    k = 0
    for b in range(count):
        body, patterns, bits = {"clean": clean, "odd": odd}[name]()
        bodies.write(f"{b}\t{b64(body)}\n")
        paths = {url_path(bits, patterns) for _ in range(6)} | ({b"/robots.txt"} if r.random() < 0.05 else set())
        for path in sorted(paths):
            url = pick([b"https://example.com"] * 9 + [b"http://example.com:8080"]) + path
            for token in {"FooBot", pick(["FooBot", "Foo", "BarBot", "NoBot", "foobot"])}:
                cases.write(f"{k}\t{b}\t{b64(url)}\t{token}\n")
                k += 1

"""probes.py make DIR / judge DIR: one small file for each kind of difference, with the answer and its source written down first.
The answer by RFC 9309 is 1 (allow), 0 (disallow) or "open", where the RFC is silent, contradicts itself or gives a MAY; Google's
is what its open-source parser 22b355ff is known to do. `judge` prints a table of every voice and stops if an answer is missing."""
import base64
import sys

A, D = "1", "0"
FOO = b"User-agent: *\n"
PROBES = [  # name, body, path, RFC 9309, its source, Google
    ("CRLF line ends", b"User-agent: *\r\nDisallow: /a\r\n", b"/a", D, "2.2 EOL", D),
    ("CR line ends", b"User-agent: *\rDisallow: /a\r", b"/a", D, "2.2 EOL", D),
    ("empty line between agent and rule", b"User-agent: *\n\nDisallow: /a\n", b"/a", D, "2.2 group", D),
    ("space before the colon", b"User-agent : *\nDisallow : /a\n", b"/a", D, "2.2 rule", D),
    ("comment after a value", FOO + b"Disallow: /a # x\n", b"/a", D, "2.2 EOL", D),
    ("Sitemap between two agents", b"User-agent: FooBot\nSitemap: https://example.com/s.xml\nUser-agent: BarBot\nDisallow: /a\n", b"/a", D, "2.2.4 other records MUST NOT interfere", D),
    ("unknown line between two agents", b"User-agent: FooBot\nFoo: x\nUser-agent: BarBot\nDisallow: /a\n", b"/a", D, "2.2.4 other records MUST NOT interfere", D),
    ("Crawl-delay that is no number", FOO + b"Crawl-delay: x\nDisallow: /a\n", b"/a", D, "2.2.4 other records MUST NOT interfere", D),
    ("token in another case", b"User-agent: foobot\nDisallow: /a\n", b"/a", D, "2.2.1 case-insensitive", D),
    ("group name that starts the token", b"User-agent: Foo\nDisallow: /a\n", b"/a", A, "2.2.1 the product token", A),
    ("group name that is longer", b"User-agent: FooBot-News\nDisallow: /a\n", b"/a", A, "2.2.1 the product token", A),
    ("group name with a version", b"User-agent: FooBot/1.0\nDisallow: /a\n", b"/a", "open", "2.2 product-token refuses it", D),
    ("two groups of one agent", b"User-agent: FooBot\nDisallow: /a\n\nUser-agent: BarBot\nDisallow: /\n\nUser-agent: FooBot\nDisallow: /b\n", b"/b", D, "2.2.1 MUST be combined", D),
    ("two groups of *", b"User-agent: *\nDisallow: /a\n\nUser-agent: BarBot\nDisallow: /\n\nUser-agent: *\nDisallow: /b\n", b"/b", "open", "2.2.1 says 'the group'", D),
    ("own group beats *", b"User-agent: *\nDisallow: /\n\nUser-agent: FooBot\nDisallow: /b\n", b"/a", A, "2.2.1", A),
    ("longer Allow after Disallow", FOO + b"Disallow: /a\nAllow: /a/b\n", b"/a/b", A, "2.2.2 most specific", A),
    ("longer Disallow after Allow", FOO + b"Allow: /\nDisallow: /a\n", b"/a", D, "2.2.2 most specific", D),
    ("equal Allow and Disallow", FOO + b"Disallow: /a\nAllow: /a\n", b"/a", A, "2.2.2 SHOULD", A),
    ("empty Disallow", FOO + b"Disallow:\n", b"/a", "open", "2.2 empty-pattern; no meaning given", A),
    ("path in another case", FOO + b"Disallow: /A\n", b"/a", A, "2.2.2 SHOULD, case-sensitive", A),
    ("* in the middle", FOO + b"Disallow: /*b\n", b"/a/b", D, "2.2.3", D),
    ("$ at the end, longer URL", FOO + b"Disallow: /a$\n", b"/ab", A, "2.2.3", A),
    ("$ at the end, URL with a query", FOO + b"Disallow: /a$\n", b"/a?x", A, "2.2.3", A),
    ("$ inside a rule", FOO + b"Disallow: /a$b\n", b"/a$b", "open", "2.2.3 against 2.2 path-pattern", D),
    ("rule with a query", FOO + b"Disallow: /a?b\n", b"/a?bc", D, "2.2.2", D),
    ("URL that ends in ?", FOO + b"Disallow: /*?\n", b"/a?", D, "2.2.2", D),
    ("rule %7E, URL ~", FOO + b"Disallow: /%7Ea\n", b"/~a", "open", "2.2.2 decodes 'the URI', not the rule", A),
    ("rule ~, URL %7E", FOO + b"Disallow: /~a\n", b"/%7Ea", D, "2.2.2 Figure 4", A),
    ("rule é, URL %C3%A9", FOO + "Disallow: /é\n".encode(), b"/%C3%A9", D, "2.2.2 Figure 4", D),
    ("rule %2F, URL /", FOO + b"Disallow: /a%2Fb\n", b"/a/b", A, "2.2.2 reserved", A),
    ("rule %2f, URL %2F", FOO + b"Disallow: /a%2fb\n", b"/a%2Fb", D, "RFC 3986 6.2.2.1", D),
    ("/robots.txt itself", FOO + b"Disallow: /\n", b"/robots.txt", A, "2.2.2 implicitly allowed", D),
    ("byte-order mark", b"\xef\xbb\xbfUser-agent: *\nDisallow: /a\n", b"/a", "open", "silent", D),
    ("a comment that is not UTF-8", b"# \xff\nUser-agent: *\nDisallow: /a\n", b"/a", D, "2.3.1.5 MUST use the parseable rules", D),
    ("rule before any group", b"Disallow: /a\n", b"/a", A, "2.2.2 SHOULD ignore", A),
    ("Dissallow", FOO + b"Dissallow: /a\n", b"/a", "open", "2.2.4 MAY", D),
    ("no colon", FOO + b"Disallow /a\n", b"/a", "open", "2.2.4 MAY", D),
    ("/* against /", FOO + b"Allow: /\nDisallow: /*\n", b"/a", "open", "2.2.2 'most octets'", D),
    ("Disallow: *", FOO + b"Disallow: *\n", b"/a", "open", "2.2 path-pattern refuses it", D),
]
# "required" holds over the readings of the published model, and design/rfc9309-matcher.md (D19) leaves these out of it.
OUTSIDE_THE_MODEL = {"no colon"}
VOICES = ["stdlib", "protego", "robotspy", "temoto", "grobotstxt", "texting_robots", "robotstxt", "robotxt", "robots-parser", "crawler-commons", "spatie", "r-robotstxt", "r-spiderbar"]
d = sys.argv[2]
if sys.argv[1] == "make":
    b64 = lambda b: base64.b64encode(b).decode()
    with open(d + "/bodies.tsv", "w") as bodies, open(d + "/cases.tsv", "w") as cases:
        for i, p in enumerate(PROBES):
            bodies.write(f"{i}\t{b64(p[1])}\n")
            cases.write(f"{i}\t{i}\t{b64(b'https://example.com' + p[2])}\tFooBot\n")
    sys.exit()


def column(name, at=1):
    rows = [l.rstrip("\n").split("\t") for l in open(f"{d}/answers/{name}.tsv", encoding="utf-8")]
    if [r[0] for r in rows] != [str(i) for i in range(len(PROBES))]:
        sys.exit(name + ": a missing answer")
    return [r[at] for r in rows]


google, v1, rfc, basis = column("google"), column("ours"), column("ours", 5), column("ours", 7)
voices = {v: column(v) for v in VOICES}
bad = 0
print("| Case | RFC 9309 | Source | Google | " + " | ".join(VOICES) + " |\n|" + "---|" * (len(VOICES) + 4))
for i, (name, _, _, want, source, g) in enumerate(PROBES):
    if google[i] != g or v1[i] != g or (want != "open" and rfc[i] != want) or (want == "open") != (basis[i] == "choice" or name in OUTSIDE_THE_MODEL):
        bad += 1
        print("UNEXPECTED", name, "Google", google[i], "ours", v1[i], "rfc9309", rfc[i], basis[i])
    word = {"1": "allow", "0": "disallow"}
    show = lambda a: "error" if a.startswith("E:") else "" if a == (g if want == "open" else want) else word[a]
    print(f"| {name} | {word.get(want, 'open')} | {source} | {word[g]} | " + " | ".join(show(voices[v][i]) for v in VOICES) + " |")
sys.exit(bool(bad))

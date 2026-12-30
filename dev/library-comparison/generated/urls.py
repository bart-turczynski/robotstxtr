"""urls.py SEED COUNT OUT: absolute http(s) URLs, most of them odd, as id TAB base64."""
import base64
import random
import sys

r = random.Random(sys.argv[1])
pick = r.choice
HOSTS = ["example.com", "EXAMPLE.com", "example.com.", "a.b.example.com", "bücher.example", "BÜCHER.example", "xn--bcher-kva.example", "xn--a.example", "faß.de", "日本.jp", "例え。テスト",
         "127.0.0.1", "127.1", "0x7f.1", "017700000001", "2130706433", "1.2.3.4.", "256.1.1.1", "[::1]", "[2001:db8::1]", "[2001:0DB8::0001]", "[::ffff:1.2.3.4]", "[::1", "[fe80::1%25eth0]",
         "ex%61mple.com", "example%2Ecom", "example.com%00", "a_b.example", "-a.example", "a-.example", "a..b", ".a.example", "a b.example", "exa\u00admple.com", "ａ.example", "ex*ample.com", "a.example;b", "a'b.example",
         "x" * 63 + ".example", "x" * 64 + ".example", "ab--c.example", "1.example", "example.1", "example.0x1", "localhost", "", "a,b.example", "a!b.example", "a~b.example", "a^b.example", "a|b.example", "a<b.example", "é.example", "e\u0301.example", "☃.net", "a\u200db.example"]
PORTS = [""] * 8 + [":80", ":443", ":8080", ":0", ":65535", ":65536", ":", ":080", ":0443", ":8a", ":+80", ": 80"]
USER = [""] * 12 + ["u@", "u:p@", "@", "u@v@", "u%40@", ":@", "a:b:c@", "ü@", "a/b@", "a?b@", "a;b@"]
BITS = ["a", "b", "/", "/", ".", "..", "%2e", "%2E", "%2F", "%2f", "é", "%C3%A9", "%", "%4", "%zz", " ", "\"", "<", ">", "`", "{", "}", "|", "^", "\\", "'", ";", "=", "&", "+", "*", "$", "~", "%7E", "[", "]", "(", ")", "!", "@", ":", ",", "//", "/./", "/../", "\t", "日", "%20", "\u00a0", "\x7f", "A"]
with open(sys.argv[3], "w") as out:
    for k in range(int(sys.argv[2])):
        scheme = pick(["http", "https", "https", "https", "HTTP", "hTTps"])
        slashes = pick(["://"] * 30 + [":/", ":", ":///", ":\\\\"])
        path = "".join(pick(BITS) for _ in range(r.randint(0, 7)))
        query = pick(["", "", "?", "?" + "".join(pick(BITS) for _ in range(r.randint(0, 5)))])
        frag = pick(["", "", "", "#", "#a", "#a?b/../c", "#é"])
        easy = r.random() < 0.6
        u = scheme + slashes + ("" if easy else pick(USER)) + ("example.com" if easy else pick(HOSTS)) + ("" if easy else pick(PORTS)) + pick(["", "/", "/", "/", "/"]) + path + query + frag
        u = pick([""] * 40 + [" ", "\t", "\x01"]) + u + pick([""] * 40 + [" ", "\n"])
        out.write(f"{k}\t{base64.b64encode(u.encode()).decode()}\n")

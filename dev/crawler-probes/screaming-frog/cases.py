"""The one table of robots.txt cases for a desktop crawler (robotstxtr#37, #39).

The server, the predictions, the run and the report all read CASES. One case is one origin: a port
on 127.0.0.1. In a rule file, {T} is the crawler's own token, {SHORT} a shorter form of it and
{OTHER} the token of a crawler that is not running. Every page answers 200, so a page that was
requested was allowed.

    python3 cases.py json googlebot     # the filled-in table, for predict.R
    python3 cases.py hex googlebot      # the same for Predict.java
    python3 cases.py urls googlebot rules > list.txt
"""

import json
import sys

HOST = "127.0.0.1"
BASE_PORT = 18700

# The answers written by hand below are Google's for the token Googlebot. Google's parser reads a name
# up to the first character that is not a letter, - or _, so in a file it sees "Screaming" where the
# file says "Screaming Frog SEO Spider"; predict.R asks for that token.
#
# token, a shorter form of it, a crawler that is not running, the User-Agent header to send
AGENTS = {
    "frog": ("Screaming Frog SEO Spider", "Screaming Frog", "Googlebot", "Screaming Frog SEO Spider/25.1"),
    "googlebot": (
        "Googlebot",
        "Google",
        "Screaming Frog SEO Spider",
        "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
    ),
    # Only for predictions: the tokens the Bing and Yandex matchers accept.
    "bingbot": ("bingbot", "bing", "Googlebot", "bingbot/2.0"),
    "yandexbot": ("YandexBot", "Yand", "Googlebot", "YandexBot/3.0"),
}

STAR = "User-agent: *\n"
CASES = []


def rules(name, asks, robots, google):
    """A 200 robots.txt. `google` is the hand-written expectation for each target, True = allowed."""
    CASES.append({"id": name, "set": "rules", "asks": asks, "robots": robots, "google": google, "plan": {}})


def fetch(name, asks, google, plan, robots=STAR + "Disallow: /p/\n"):
    """A robots.txt that fails, redirects or is late. `google` is what design/engine-profiles.md says."""
    CASES.append(
        {
            "id": name,
            "set": "fetch",
            "asks": asks,
            "robots": robots,
            "google": google,
            "plan": plan,
            "targets": plan.get("targets", ["/ok/x", "/p/x"]),
        }
    )


# --- #37: how it reads the rules -----------------------------------------------------------------
rules(
    "r01-longest",
    "1. longest match or first match",
    STAR + "Disallow: /a/\nAllow: /a/b/\nAllow: /c/\nDisallow: /c/d/\n",
    {"/a/b/x": True, "/a/x": False, "/c/d/x": False, "/c/x": True},
)
rules(
    "r02-tie",
    "2. Allow and Disallow of equal length, in both orders and with a wildcard",
    STAR + "Disallow: /t/\nAllow: /t/\nAllow: /u/\nDisallow: /u/\nDisallow: /w/\nAllow: /w*\nDisallow: /dc/\n",
    {"/t/x": True, "/u/x": True, "/w/x": True, "/dc/x": False},
)
rules(
    "r03-dollar",
    "3. $ as an end anchor",
    STAR + "Disallow: /*.pdf$\nDisallow: /e/$\n",
    {"/f.pdf": False, "/f.pdfx": True, "/f.pdf?x=1": True, "/e/": False, "/e/x": True},
)
rules(
    "r04-star",
    "4. * inside a path",
    STAR + "Disallow: /m/*/private/\n",
    {"/m/1/private/x": False, "/m/1/2/private/x": False, "/m/private/x": True, "/m/1/x": True},
)
rules("r05a-empty-disallow", "5. an empty Disallow alone", STAR + "Disallow:\n", {"/ok/x": True, "/": True})
rules(
    "r05b-empty-after-rule",
    "5. an empty Disallow after a real one: does it clear it?",
    STAR + "Disallow: /e/\nDisallow:\n",
    {"/e/x": False, "/ok/x": True},
)
rules(
    "r06-no-slash",
    "6. a path with no leading slash",
    STAR + "Disallow: nos/\nDisallow: /dc/\n",
    {"/nos/x": True, "/x/nos/x": True, "/dc/x": False},
)
rules(
    "r07a-longer-name",
    "7. a group for a longer name must not bind the shorter one",
    "User-agent: {T}-News\nDisallow: /own/\n\n" + STAR + "Disallow: /star/\n",
    {"/own/x": True, "/star/x": False},
)
rules(
    "r07b-shorter-name",
    "7. a group for a shorter name (substring or prefix match)",
    "User-agent: {SHORT}\nDisallow: /own/\n\n" + STAR + "Disallow: /star/\n",
    {"/own/x": True, "/star/x": False},
)
rules(
    "r07c-upper-case",
    "7. the name in capitals",
    "User-agent: {T_UPPER}\nDisallow: /own/\n\n" + STAR + "Disallow: /star/\n",
    {"/own/x": False, "/star/x": True},
)
rules(
    "r07d-which-group",
    "7. which group the User-Agent setting selects",
    "User-agent: {T}\nDisallow: /own/\n\nUser-agent: {OTHER}\nDisallow: /other/\n\n" + STAR + "Disallow: /star/\n",
    {"/own/x": False, "/other/x": True, "/star/x": True},
)
rules(
    "r08-two-groups",
    "8. two groups for one crawler: merged, first or last",
    "User-agent: {T}\nDisallow: /g1/\n\n" + STAR + "Disallow: /star/\n\nUser-agent: {T}\nDisallow: /g2/\n",
    {"/g1/x": False, "/g2/x": False, "/star/x": True},
)
rules(
    "r09-escapes",
    "9. escaped against literal characters",
    STAR + "Disallow: /a%2Fb/\nDisallow: /h%2fx/\nDisallow: /\u00e9/\nDisallow: /%7Eu/\n",
    {"/a/b/x": True, "/a%2Fb/x": False, "/h%2Fx/x": False, "/%C3%A9/x": False, "/~u/x": True},
)
rules(
    "r10-malformed",
    "10. a missing colon, misspelled and unknown names",
    STAR + "Disallow /n1/\nDisalow: /n2/\nDissallow: /n3/\nForbid: /n4/\nDisallow: /dc/\n",
    {"/n1/x": False, "/n2/x": False, "/n3/x": False, "/n4/x": True, "/dc/x": False},
)
rules(
    "r10c-commons-names",
    "10. misspellings that crawler-commons knows; of these Google reads only Disallows",
    STAR + "Disllow: /k1/\nDesallow: /k2/\nDsallow: /k3/\nDisallows: /k4/\nDisallow: /dc/\n",
    {"/k1/x": True, "/k2/x": True, "/k3/x": True, "/k4/x": False, "/dc/x": False},
)
rules(
    "r10b-before-group",
    "10. a rule before the first User-agent line",
    "Disallow: /n5/\n" + STAR + "Disallow: /dc/\n",
    {"/n5/x": True, "/dc/x": False},
)

# The ready set of agent-view-lab, 2026-11-12/parser-cases, rl20 to rl30, with {T} for its token.
CTL = STAR + "Disallow: /dc/\n"


def lab(host, asks, robots, case_allowed=False):
    rules(f"l{host}", f"lab rl{host}: {asks}", robots, {"/ok/x": True, "/dc/x": False, "/t/x": case_allowed})


lab(20, "Crawl-delay inside a stacked User-agent run",
    "User-agent: {T}\nCrawl-delay: 10\n" + STAR + "Disallow: /t/\n\nUser-agent: {T}\nDisallow: /dc/\n")
lab(21, "Content-Signal ends a * run before another name",
    STAR + "Content-Signal: ai-train=no\n\n\nUser-agent: __usage_ai-training\nDisallow: /t/\n\n" + CTL)
lab(22, "a byte order mark", "\ufeffUser-agent: {T}\nDisallow: /t/\nDisallow: /dc/\n\n" + CTL)
lab(23, "a name with /1.0 after it", "User-agent: {T}/1.0\nDisallow: /t/\nDisallow: /dc/\n\n" + CTL)
lab(24, "a space before the colon", "User-agent: {T}\nDisallow : /t/\nDisallow: /dc/\n")
lab(25, "CR CR LF line ends", "User-agent: {T}\r\r\nDisallow: /t/\r\r\nDisallow: /dc/\n\n" + CTL)
lab(26, "CR line ends", "User-agent: {T}\rDisallow: /t/\rDisallow: /dc/\n\n" + CTL)
lab(27, "rule length counts the *", "User-agent: {T}\nDisallow: /t/\nAllow: /t*\nDisallow: /dc/\n", True)
lab(28, "an empty User-agent value inside a run",
    "User-agent: {T}\nUser-agent:\nDisallow: /t/\n\nUser-agent: {T}\nDisallow: /dc/\n")
lab(29, "DisallowAITraining as a name", "User-agent: {T}\nDisallowAITraining: /t/\nDisallow: /dc/\n")
lab(30, "Useragent as a name", "Useragent: {T}\nDisallow: /t/\nDisallow: /dc/\n\n" + CTL)

# --- #39: what it does when robots.txt fails -------------------------------------------------------
# Every failing answer carries a body that disallows /p/. So: /ok/ and /p/ requested = crawls as if
# there were no robots.txt; only /ok/ requested = it obeyed the body; neither = it stays out.
ALL, NONE, RULES = "allow all", "disallow all", "use the rules"
fetch("f200", "control", RULES, {"status": 200})
for code, said in ((404, ALL), (410, ALL), (403, ALL), (401, ALL), (429, "not documented"),
                   (500, NONE + " (then a cached copy)"), (503, NONE + " (then a cached copy)")):
    fetch(f"f{code}", f"status {code}", said, {"status": code})
for hops in (1, 2, 3, 4, 5, 6, 10, 21):
    fetch(f"f-hops{hops:02d}", f"{hops} redirect(s), then 200", RULES if hops <= 5 else ALL + " (as 404)", {"hops": hops})
fetch("f-other-port", "redirect to another port, whose file has the rules", RULES + " (inferred)", {"to": "port"})
fetch("f-other-name", "redirect to the name localhost on another port", RULES + " (inferred)", {"to": "name"})
fetch("f-no-location", "301 with no Location", "not documented", {"status": 301})
fetch("f-loop", "two files that redirect to each other", "not documented", {"loop": True})
fetch("f-slow10", "the answer starts after 10 s", RULES, {"status": 200, "delay": 10})
fetch("f-slow90", "the answer starts after 90 s", NONE + " (then a cached copy)", {"status": 200, "delay": 90})
fetch("f-cut", "the connection closes with no answer", NONE + " (then a cached copy)", {"cut": True})

# One rule at each byte offset, comment padding between them; the lines and limits of rl299
# (design/crawler-fetch-probes.md, "Size").
SIZE_RULES = {"/s1/": 14, "/s2/": 499_985, "/s3/": 500_100, "/s4/": 512_000, "/s5/": 524_288, "/s6/": 1_048_600}


def big_body():
    out = STAR.encode()
    for path, offset in SIZE_RULES.items():
        gap = offset - len(out)
        while gap > 0:  # lines of at most 100 bytes, and never a last one too short to be a comment
            n = gap if gap <= 100 else min(100, gap - 2)
            out += b"#" + b"-" * (n - 2) + b"\n"
            gap -= n
        assert len(out) == offset, (path, len(out))
        out += f"Disallow: {path}\n".encode()
    return out.decode()


fetch("f-big", "1 MiB body, one rule at each limit", "rules in the first 500 KiB (512,000 bytes)",
      {"status": 200, "targets": ["/ok/x", *(p + "x" for p in SIZE_RULES)]}, big_body())


def table(agent):
    """The cases as one crawler meets them: names filled in, ports assigned."""
    token, short, other, _ = AGENTS[agent]
    out = []
    for i, c in enumerate(CASES):
        text = c["robots"].replace("{T_UPPER}", token.upper()).replace("{T}", token)
        text = text.replace("{SHORT}", short).replace("{OTHER}", other)
        assert "{" not in text, c["id"]
        targets = list(c.get("targets") or c["google"])
        out.append({**c, "robots": text, "targets": targets, "port": BASE_PORT + 1 + i, "token": token})
    return out


# The origin that f-other-port and f-other-name redirect to.
TARGET_PORT = BASE_PORT + 99


def urls(agent, which):
    return [f"http://{HOST}:{c['port']}{t}" for c in table(agent) if c["set"] == which for t in c["targets"]]


if __name__ == "__main__":
    if sys.argv[1] == "json":
        rows = table(sys.argv[2])
        json.dump([{k: r[k] for k in ("id", "set", "robots", "targets", "port", "token")} for r in rows], sys.stdout)
    elif sys.argv[1] == "hex":
        for r in table(sys.argv[2]):
            if r["set"] == "rules" or r["id"] in ("f200", "f-big"):
                hexed = r["robots"].encode().hex()
                print(r["id"], r["token"], r["port"], " ".join(r["targets"]), hexed, sep="\t")
    else:
        print("\n".join(urls(sys.argv[2], sys.argv[3])))

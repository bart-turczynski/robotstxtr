"""An independent reading of RFC 9309, written from its text and from the list of open points in design/rfc9309-matcher.md,
without the package's code. `decide(body, url, token, x)` gives (allowed, line). `x` changes a point where the RFC is silent, gives a
MAY or a SHOULD, or contradicts itself; READINGS lists the values, the documented choice first. Not modeled: the encoding bridge
`transcode`, the two Figure 4 readings of reserved octets and files over 512,000 bytes."""
import re

READINGS = {
    "encoding": ["skip", "keep", "drop"], "bom": ["ignore", "keep"], "nul": ["malformed", "truncate", "strip"],
    "final_line": ["read", "drop"], "pattern_ws": ["skip", "cut", "keep"], "del_octet": ["octet", "control"],
    "misspelling": ["none", "one_edit"], "ua_value": ["skip", "prefix", "opaque"], "refused_rule": ["ends_agents", "ignored"],
    "pre_group_rule": ["ignore", "global"], "wildcard_groups": ["merge", "first", "last"], "slashless_star": ["accept", "grammar"],
    "slashless_other": ["skip", "prefix_slash"], "inner_dollar": ["assert", "literal", "skip"], "empty_pattern": ["none", "all"],
    "rule_decoding": ["decode", "as_written"], "other_ascii": ["equal", "distinct"], "lone_percent": ["as_written", "escaped"],
    "star_unit": ["octet", "unit"], "path_case": ["sensitive", "insensitive"],
    "specificity": ["canonical_literal", "canonical_all", "represented", "as_written", "matched"],
    "tie": ["allow_all", "allow_identical", "disallow_all"], "robots_txt_query": ["exact", "any_query"],
}
DOCUMENTED = {k: v[0] for k, v in READINGS.items()}
AGAINST_A_SHOULD = {("pre_group_rule", "global"), ("path_case", "insensitive"), ("tie", "disallow_all")}
UNRESERVED = set(b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
RESERVED = set(b":/?#[]@!$&'()*+,;=")
WS = b" \t"
KEYS = (b"user-agent", b"allow", b"disallow")
LETTERS = b"abcdefghijklmnopqrstuvwxyz"


def one_edit(key):
    near = [k for k in KEYS if key in near_of(k)]
    return near[0] if len(near) == 1 else None


def near_of(word, seen={}):
    if word not in seen:
        s = set()
        for i in range(len(word) + 1):
            for c in LETTERS:
                s.add(word[:i] + bytes([c]) + word[i:])
                if i < len(word) and chr(word[i]).isalpha():
                    s.add(word[:i] + bytes([c]) + word[i + 1:])
            if i < len(word) and chr(word[i]).isalpha():
                s.add(word[:i] + word[i + 1:])
            if i + 1 < len(word) and word[i:i + 2].isalpha():
                s.add(word[:i] + word[i + 1:i + 2] + word[i:i + 1] + word[i + 2:])
        seen[word] = s - {word}
    return seen[word]


def valid(b):
    try:
        b.decode("utf-8")
        return True
    except UnicodeDecodeError:
        return False


def groups(body, x):
    """[(agents, rules)] and the rules before any group. A rule is (type, value as written, pattern, line)."""
    if x["encoding"] == "drop":
        body = body.decode("utf-8", "ignore").encode()
    if x["bom"] == "ignore" and body.startswith(b"\xef\xbb\xbf"):
        body = body[3:]
    if x["nul"] == "strip":
        body = body.replace(b"\x00", b"")
    parts = re.split(rb"\r\n|\r|\n", body)
    ended = [True] * (len(parts) - 1) + [False]
    found, outside, open_agents = [], [], False
    for number, (line, end) in enumerate(zip(parts, ended), 1):
        if not end and x["final_line"] == "drop":
            continue
        refused = x["encoding"] == "skip" and not valid(line)
        if b"\x00" in line:
            if x["nul"] == "truncate":
                line = line[:line.index(b"\x00")]
            else:
                refused = True
        line = line.split(b"#")[0].strip(WS)
        if b":" not in line:
            continue
        key, value = line.split(b":", 1)
        key, value = key.strip(WS).lower(), value.strip(WS)
        if key not in KEYS and x["misspelling"] == "one_edit":
            key = one_edit(key)
        if key not in KEYS:
            continue
        if key == b"user-agent":
            if refused:
                continue
            if not re.fullmatch(rb"[A-Za-z_-]+|\*", value):
                if x["ua_value"] == "skip":
                    continue
                value = re.match(rb"\*|[A-Za-z_-]*", value).group() if x["ua_value"] == "prefix" else b""
            if not open_agents:
                found.append(([], []))
                open_agents = True
            found[-1][0].append(value.lower())
            continue
        pattern = None if refused else read_pattern(value, x)
        if pattern is None:
            if x["refused_rule"] == "ends_agents":
                open_agents = False
            continue
        open_agents = False
        (found[-1][1] if found else outside).append((key == b"allow", value, pattern, number))
    return found, outside


def read_pattern(value, x):
    odd = rb"[\x00-\x20\x7f]" if x["del_octet"] == "control" else rb"[\x00-\x20]"
    hit = re.search(odd, value)
    if hit and x["pattern_ws"] == "skip":
        return None
    if hit and x["pattern_ws"] == "cut":
        value = value[:hit.start()]
    if not value:
        return value
    if value[:1] == b"*":
        if x["slashless_star"] == "grammar":
            return None
    elif value[:1] != b"/":
        if x["slashless_other"] == "skip":
            return None
        value = b"/" + value
    if x["inner_dollar"] == "skip" and b"$" in value[:-1]:
        return None
    return value


def units(b):
    i = 0
    while i < len(b):
        if b[i] == 37 and re.fullmatch(rb"[0-9A-Fa-f]{2}", b[i + 1:i + 3]):
            yield int(b[i + 1:i + 3], 16), True
            i += 3
        else:
            yield b[i], False
            i += 1


def form(v, escaped, rule, x):
    if escaped:
        if v in UNRESERVED and (not rule or x["rule_decoding"] == "decode"):
            return bytes([v])
        return b"%%%02X" % v
    if v == 37:
        return b"%25" if x["lone_percent"] == "escaped" else b"%"
    if v >= 128:
        return b"%%%02X" % v
    if v in b"*$":
        return b"%%%02X" % v
    if v in UNRESERVED or v in RESERVED:
        return bytes([v])
    return b"%%%02X" % v if x["other_ascii"] == "equal" else bytes([v])


def target_of(url, x):
    rest = url.split(b"#")[0].split(b"://", 1)[1]
    cut = re.search(rb"[/?]", rest)
    rest = rest[cut.start():] if cut else b"/"
    rest = rest if rest.startswith(b"/") else b"/" + rest
    return [form(v, e, False, x) for v, e in units(rest)]


def tokens_of(pattern, x):
    out, pos = [], 0
    n = sum(1 for _ in units(pattern))
    for i, (v, e) in enumerate(units(pattern)):
        if not e and v == 42:
            out.append("*")
        elif not e and v == 36 and (i == n - 1 or x["inner_dollar"] == "assert"):
            out.append("$")
        else:
            out.append(form(v, e, True, x))
    return out


def consumed(tokens, target, x):
    """The largest number of octets of the target that a match takes, None without one."""
    if x["star_unit"] == "octet":
        target = [bytes([c]) for c in b"".join(target)]
        tokens = [t for u in tokens for t in ([u] if isinstance(u, str) else [bytes([c]) for c in u])]
    if x["path_case"] == "insensitive":
        target = [t.lower() for t in target]
        tokens = [t if isinstance(t, str) else t.lower() for t in tokens]
    at = {0}
    for t in tokens:
        if t == "*":
            at = set(range(min(at), len(target) + 1))
        elif t == "$":
            at = {i for i in at if i == len(target)}
        else:
            at = {i + 1 for i in at if i < len(target) and target[i] == t}
        if not at:
            return None
    return sum(len(t) for t in target[:max(at)])


def score(rule, tokens, taken, x):
    how = x["specificity"]
    if how == "matched":
        return taken
    if how == "as_written":
        return len(rule[1])
    literal = [t for t in tokens if not isinstance(t, str)]
    if how == "represented":
        return len(literal)
    return sum(map(len, literal)) + (len(tokens) - len(literal) if how == "canonical_all" else 0)


def decide(body, url, token, x=DOCUMENTED):
    target = target_of(url, x)
    text = b"".join(target)
    if text == b"/robots.txt" or (x["robots_txt_query"] == "any_query" and text.startswith(b"/robots.txt?")):
        return True, None
    found, outside = groups(body, x)
    mine = [g for g in found if token.lower().encode() in g[0]]
    if not mine:
        mine = [g for g in found if b"*" in g[0]]
        if x["pre_group_rule"] == "global" and outside:
            mine = [([b"*"], outside)] + mine
        if mine and x["wildcard_groups"] != "merge":
            mine = [mine[0 if x["wildcard_groups"] == "first" else -1]]
    best = {}
    for rule in (r for g in mine for r in g[1]):
        if not rule[2]:
            if x["empty_pattern"] == "none":
                continue
            tokens, taken = [], 0
        else:
            tokens = tokens_of(rule[2], x)
            taken = consumed(tokens, target, x)
            if taken is None:
                continue
        s = score(rule, tokens, taken, x)
        if rule[0] not in best or s > best[rule[0]][0]:
            best[rule[0]] = (s, rule[3], {tuple(tokens)})
        elif s == best[rule[0]][0]:
            best[rule[0]][2].add(tuple(tokens))
    if False not in best:
        return True, best[True][1] if best else None
    if True not in best or best[False][0] > best[True][0]:
        return False, best[False][1]
    if best[True][0] == best[False][0]:
        if x["tie"] == "disallow_all" or (x["tie"] == "allow_identical" and not best[True][2] & best[False][2]):
            return False, best[False][1]
    return True, best[True][1]

"""Offline v1 reference renderer and adapter verifier. See tests/spec/README.md."""
import argparse
import hashlib
import itertools
import json
from pathlib import Path
import re
import subprocess
import sys

SPEC = Path(__file__).resolve().parents[1] / "tests" / "spec"
TRACE = ("reason", "group_token", "matched_line")
OUTCOMES = ("allow", "disallow", "non-decision")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate key {key}")
        result[key] = value
    return result


def decode(raw):
    def invalid(value):
        raise ValueError(f"invalid number {value}")

    obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique, parse_constant=invalid)
    require(isinstance(obj, dict), "expected a JSON object")
    json.dumps(obj, ensure_ascii=False).encode("utf-8")  # reject lone surrogates
    return obj


def rows(raw):
    for line in raw.removesuffix(b"\n").split(b"\n"):
        yield decode(line)


def body_bytes(value):
    require(isinstance(value, str) and re.fullmatch(r"(?:[a-fA-F0-9]{2})*", value),
            "invalid body_hex")
    return bytes.fromhex(value)


def positive(n):
    return type(n) is int and n > 0


def text(s):
    return isinstance(s, str) and s.strip()


def fields(profile):
    names = TRACE + (("groups",) if profile["inventory"] else ())
    if profile.get("token_inventory"):
        names += ("reading", "selected", "rules")
    return names


def decode_rules(rules):
    require(isinstance(rules, list), "invalid rules")
    decoded = []
    for rule in rules:
        require(isinstance(rule, list) and len(rule) == 3 and positive(rule[0])
                and rule[1] in ("allow", "disallow"), "invalid rule")
        decoded.append((rule[0], rule[1], body_bytes(rule[2])))
    return decoded


def validate_case(case, profile):
    required = fields(profile)
    require(set(case) == {"reader", "variant", "source", "decision", *required},
            f"expected decision and {required}")
    require(case["decision"] in OUTCOMES, "invalid decision")
    token = case["group_token"]
    require(text(case["reason"]) and (token is None or text(token)), "invalid explanation")
    line = case["matched_line"]
    require(line is None or positive(line), "invalid matched_line")
    if "groups" in required:
        groups = case["groups"]
        require(isinstance(groups, list) and all(
            isinstance(g, list) and g and all(map(positive, g)) for g in groups
        ), "invalid groups")
    if "reading" in required:
        require(case["reading"] in ("bingbot", "adidxbot", "canonical"), "invalid reading")
        require(isinstance(case["selected"], list) and all(map(positive, case["selected"])),
                "invalid selected groups")
        decode_rules(case["rules"])


def prepare(family, source):
    """Expand and validate the entire scope before running any child process."""
    require(family["version"] == "1" and family["recipe"] == "rfc3986", "unknown version or recipe")
    require("body_gen" not in source, "expected only body_hex")
    body = body_bytes(source["body_hex"])
    require(hashlib.sha256(body).hexdigest() == family["sha256"], "source bytes changed")
    require(text(source["user_agent"]) and text(source["target"]), "invalid input")
    evidence = family["evidence"]
    require(text(evidence[family["explanation_source"]]), "missing explanation evidence")
    profiles = family["profiles"]
    for profile in profiles.values():
        require(text(profile["version"]) and text(profile["target"])
                and type(profile["inventory"]) is bool, "invalid profile")
        if "token_inventory" in profile:
            require(profile["token_inventory"] is True and profile["inventory"],
                    "invalid token inventory")
    variants = {}
    for variant in family["variants"]:
        name = variant["id"]
        require(text(name) and name not in variants, "invalid or duplicate variant ID")
        require(set(variant) <= {"id", "url", "delete_line", "field", "token"},
                "unknown variant edit")
        edited = body
        if "field" in variant:
            require("delete_line" not in variant and body.endswith(b"\nDisallow: /x\n")
                    and variant["field"] in ("Disallow", "Disalow", "Dissallow"),
                    "invalid field substitution")
            edited = body.removesuffix(b"Disallow: /x\n") + variant["field"].encode() + b": /x\n"
        if "delete_line" in variant:
            parts = body.split(b"\n")
            n = variant["delete_line"]
            require(positive(n) and n < len(parts), "expected LF-terminated deletion")
            del parts[n - 1]
            edited = b"\n".join(parts)
        url = variant.get("url", source["target"])
        require(text(url), "invalid URL")
        token = variant.get("token", source["user_agent"])
        require(text(token), "invalid token")
        variants[name] = dict(body_hex=edited.hex(), url=url, token=token)

    remaining = set(itertools.product(variants, profiles))
    require(remaining, "empty scope")
    requests = {}
    for case in family["cases"]:
        key = case["variant"], case["reader"]
        require(key in remaining, f"duplicate or unknown case ID {key}")
        remaining.remove(key)
        validate_case(case, profiles[case["reader"]])
        require(text(evidence[case["source"]]), "missing outcome evidence")
        request = dict(version="1", reader=case["reader"],
                       recipe=family["recipe"], **variants[case["variant"]])
        # A saved stream belongs to these inputs, independent of order or assertions.
        identity = [family["family"], family["input"], case["variant"],
                    profiles[case["reader"]]["version"], request]
        encoded = json.dumps(identity, sort_keys=True, separators=(",", ":")).encode()
        rid = hashlib.sha256(encoded).hexdigest()
        requests[rid] = dict(id=rid, **request)
    require(not remaining, f"missing cases {sorted(remaining)}")
    return requests


def load(directory, name):
    paths = {p.stem: p for p in (directory / "families").glob("*.json")}
    family = decode(paths[name].read_bytes())
    require(family["family"] == name, "family name mismatch")
    if "document" in family:
        return family, prepare(family, family["document"])
    sources = [s for s in rows((directory / "compliance.jsonl").read_bytes())
               if s["id"] == family["input"]]
    require(len(sources) == 1, "missing or duplicate source ID")
    return family, prepare(family, sources[0])


def matches(key, actual, expected):
    if key == "rules":
        try:
            return decode_rules(actual) == decode_rules(expected)
        except ValueError:
            return False
    # JSON booleans and numbers must not compare equal.
    return json.dumps(actual) == json.dumps(expected)


def compare(family, requests, responses, scope):
    pending = dict(zip(requests, family["cases"]))
    require(pending, "empty scope")
    errors = []
    for row in responses:
        rid = row["id"]
        require(row["version"] == "1" and rid in pending, f"unknown or duplicate response {rid}")
        case = pending.pop(rid)
        keys = ("decision",)
        if scope == "explanation":
            keys += fields(family["profiles"][case["reader"]])
        for key in keys:
            if key not in row or not matches(key, row[key], case[key]):
                got = json.dumps(row[key]) if key in row else "<missing>"
                errors.append(f"{case['variant']}/{case['reader']} {key}: "
                              f"expected {json.dumps(case[key])}, got {got}")
    require(not pending, f"missing responses {list(pending)}")
    return errors


def render(family, requests):
    print(f"# {family['statement']}\n\n{family['scope']}")
    location = "inline document" if "document" in family else "compliance.jsonl"
    print(f"\nReviewed expectations for {family['input']} ({location}).")
    print("Default rfc3986 recipe v1 (ADR 0003).")
    for reader, p in family["profiles"].items():
        print(f"- {reader} v{p['version']} targets {p['target']}")
    print("\nDecision evidence appears beside each verdict. All explanation fields "
          f"use {family['explanation_source']} evidence. Groups list agent and rule lines.")
    detailed = any(p.get("token_inventory") for p in family["profiles"].values())
    if detailed:
        print("Selected groups use start lines. Rules list line, type and raw value in hex.")
    print("\nVariant | Reader | Decision | Evidence | Reason | Token | Winner | Groups"
          + (" | Reading | Selected | Rules" if detailed else ""))
    print("---|---|---|---|---|---|---|---" + ("|---|---|---" if detailed else ""))
    for case in family["cases"]:
        print(" | ".join(str(case[k]) for k in ("variant", "reader", "decision", "source",
                                                "reason", "group_token")),
              "|", case["matched_line"] or "none", "|", case.get("groups", "unavailable"),
              end=" | " if detailed else "\n")
        if detailed:
            print(" | ".join(str(case.get(k, "unavailable")) for k in
                             ("reading", "selected", "rules")))
    for name, note in family["evidence"].items():
        print(f"\n**{name}** {note}")

    print("\n## Replay from supplied bytes\n\nLine numbers and byte offsets start at one.")
    for variant in family["variants"]:
        group = [r for r, c in zip(requests.values(), family["cases"])
                 if c["variant"] == variant["id"]]
        req = group[0]
        body = body_bytes(req["body_hex"])
        print(f"\n### {variant['id']}  \n{req['url']} with token {req['token']}\n\n~~~")
        offset = 1
        for line, part in enumerate(body.splitlines(keepends=True), 1):
            print(f"{line} @{offset} {part!r}")
            offset += len(part)
        print("~~~\n\n~~~r")
        if all(b in (9, 10, 13) or 32 <= b < 127 for b in body):
            print(f"body <- charToRaw({json.dumps(body.decode('ascii'))})")
        else:
            print("body <- as.raw(c(" + ", ".join(f"0x{b:02x}" for b in body) + "))")
        for r in group:
            print("robotstxtr::robots_evaluate_text_v1(body, "
                  f"{json.dumps(r['url'])}, reader = {json.dumps(r['reader'])}, "
                  f"robots_product_token = {json.dumps(r['token'])})$results")
        print("~~~")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--spec", type=Path, default=SPEC)
    parser.add_argument("--family", default="group-boundaries")
    parser.add_argument("--scope", choices=("decision", "explanation"), default="explanation")
    parser.add_argument("action", choices=("render", "requests", "verify"))
    parser.add_argument("adapter", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    family, requests = load(args.spec, args.family)
    if args.action == "render":
        render(family, requests)
        return 0
    payload = "".join(json.dumps(r) + "\n" for r in requests.values()).encode()
    if args.action == "requests":
        sys.stdout.buffer.write(payload)
        return 0
    if args.adapter:
        raw = subprocess.run(args.adapter, input=payload, stdout=subprocess.PIPE, check=True).stdout
    else:
        raw = sys.stdin.buffer.read()
    errors = compare(family, requests, rows(raw), args.scope)
    if errors:
        print(*errors, sep="\n", file=sys.stderr)
        return 1
    print(f"{args.family} v1 {args.scope}: {len(requests)} passed")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"replay: {error}")

"""Developer commands for the offline replay protocol. Run via tools/spec.R."""
import argparse
from contextlib import redirect_stdout
import hashlib
import json
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile

import replay


def select(spec, args):
    paths = sorted((spec / "families").glob("*.json"))
    replay.require(paths, f"no family modules in {spec / 'families'}")
    if args.action == "test":
        paths = [p for p in paths if p.stem == args.family]
        replay.require(paths, f"unknown family {args.family!r} in {spec / 'families'}")
    if args.action == "explain":
        paths = [p for p in paths if replay.decode(p.read_bytes())["input"] == args.input]
        replay.require(paths, f"unknown input {args.input!r} in {spec / 'families'}")
    for path in paths:
        try:
            family, requests = replay.load(spec, path.stem)
            for key in ("statement", "scope", "input"):
                replay.require(replay.text(family[key]), f"empty {key}")
            yield family, requests
        except KeyError as error:
            raise ValueError(f"{path}: missing field or unresolved reference {error}") from error
        except (ValueError, TypeError, AttributeError) as error:
            raise ValueError(f"{path}: {error}") from error


def reference(spec, args, output):
    with output.open("w", encoding="utf-8", newline="\n") as stream, redirect_stdout(stream):
        modules = list(select(spec, args))
        print("# Replay index\n")
        for family, _ in modules:
            print(f"- {family['input']} — families/{family['family']}.json")
        for family, requests in modules:
            print()
            replay.render(family, requests)
    return output.read_bytes()


def run_adapter(rscript, work, requests):
    for name in ("DESCRIPTION", "NAMESPACE"):
        shutil.copyfile(name, work / name)
    for name in ("R", "src", "inst/extdata"):
        shutil.copytree(name, work / name, ignore=shutil.ignore_patterns("*.o", "*.so", "*.dll"))
    payload = "".join(json.dumps(r) + "\n" for r in requests.values()).encode()
    command = [rscript, "--vanilla", "-e", 'source("tools/spec.R")', "-e", "spec_adapter()", str(work)]
    result = subprocess.run(command, input=payload, stdout=subprocess.PIPE, check=True)
    return list(replay.rows(result.stdout))


def explain(family, requests, responses, errors):
    replay.render(family, requests)
    print("\n## Actual adapter results (tests/spec/adapter.R)")
    print("Internal parser stages are opaque. Only reported fields are compared.")
    print("First observable difference from expectations:", errors[0] if errors else "none")
    actual = {row["id"]: row for row in responses}
    by_variant = {}
    for rid, case in zip(requests, family["cases"]):
        variant, reader = case["variant"], case["reader"]
        row = actual[rid]
        by_variant.setdefault(variant, {})[reader] = row
        print(f"\n{variant}/{reader}")
        for key in ("decision", *replay.fields(family["profiles"][reader])):
            source = case["source"] if key == "decision" else family["explanation_source"]
            value = json.dumps(row[key]) if key in row else "<missing>"
            print(f"  {key}: expected {json.dumps(case[key])}, actual {value} [{source}]")

    # A passing replay can still demonstrate a difference between readers.
    for variant, readers in by_variant.items():
        for key in ("decision", *replay.TRACE, "groups"):
            values = {name: json.dumps(row[key]) for name, row in readers.items() if key in row}
            if len(set(values.values())) > 1:
                detail = ", ".join(f"{k}={v}" for k, v in values.items())
                print(f"First observed reader difference: {variant} {key}: {detail}")
                return
    print("First observed reader difference: none in comparable fields")


def main(argv, spec=replay.SPEC):
    parser = argparse.ArgumentParser(prog="Rscript tools/spec.R")
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("explain").add_argument("input", metavar="INPUT_ID")
    actions.add_parser("test", allow_abbrev=False).add_argument("--family", required=True)
    actions.add_parser("render", allow_abbrev=False).add_argument(
        "--check", action="store_true", required=True)
    rscript, *options = argv
    args = parser.parse_args(options)
    Path("tmp").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir="tmp", prefix="spec-") as directory:
        work = Path(directory).resolve()
        if args.action == "render":
            first = reference(spec, args, work / "first.md")
            second = reference(spec, args, work / "second.md")
            replay.require(first == second, "rendered references differ between passes")
            print("Reference checks passed. SHA-256:", hashlib.sha256(first).hexdigest())
            return

        modules = list(select(spec, args))
        requests = {rid: req for _, batch in modules for rid, req in batch.items()}
        responses = run_adapter(rscript, work, requests)
        for row in responses:
            replay.require(row.get("id") in requests, f"unknown response ID {row.get('id')!r}")
        for family, batch in modules:
            print(f"Owner: tests/spec/families/{family['family']}.json")
            print(f"Replay: Rscript tools/spec.R explain {shlex.quote(family['input'])}")
            rows = [r for r in responses if r["id"] in batch]
            errors = replay.compare(family, batch, rows, "explanation")
            if args.action == "explain":
                explain(family, batch, rows, errors)
            if errors:
                raise ValueError("\n".join(errors))
            print(f"{family['family']} v{family['version']} explanation: {len(batch)} passed")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (ValueError, TypeError, KeyError, AttributeError, OSError, subprocess.CalledProcessError) as exc:
        print(f"spec: {exc}", file=sys.stderr)
        sys.exit(f"Replay: Rscript tools/spec.R {shlex.join(sys.argv[2:])}")

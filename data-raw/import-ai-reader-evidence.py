#!/usr/bin/env python3
"""Pin the public reader evidence exports, without tracker references.

Usage: python3 data-raw/import-ai-reader-evidence.py /path/to/agent-view-research COMMIT
Reads committed blobs only. No live probes or network access.
"""
import csv
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    repo, ref = sys.argv[1:]
    commit = subprocess.check_output(
        ["git", "-C", repo, "rev-parse", f"{ref}^{{commit}}"], text=True
    ).strip()
    root = Path(__file__).resolve().parents[1]
    dest = root / "tests/spec/ai-readers"
    dest.mkdir(parents=True, exist_ok=True)
    pin = {"repository": "https://gitlab.com/bart-turczynski/agent-view-research",
           "commit": commit,
           "transform": "Remove fp fields/columns; replace tracker IDs in prose with [probe record]. All case bytes, targets, verdicts and tiers are preserved.",
           "exports": {}}
    base = "access-and-blocklists/robots-bindings/"
    scrub = lambda text: re.sub(r"\b[A-Z][A-Z0-9]+-[a-z]{8}\b", "[probe record]", text)
    for name in ("lab-cases.jsonl", "bindings.tsv"):
        blob = subprocess.check_output(["git", "-C", repo, "show", f"{commit}:{base}{name}"])
        if name.endswith("jsonl"):
            rows = [json.loads(line) for line in blob.decode().splitlines()]
            for row in rows:
                row.pop("fp", None)
            # Hex bodies are never decoded or rewritten.
            output = "".join(scrub(json.dumps(row, ensure_ascii=False)) + "\n" for row in rows)
        else:
            reader = csv.DictReader(io.StringIO(blob.decode()), delimiter="\t")
            fields = [field for field in reader.fieldnames if field != "fp"]
            rows = list(reader)
            stream = io.StringIO(newline="")
            writer = csv.DictWriter(stream, fieldnames=fields, delimiter="\t", lineterminator="\n")
            writer.writeheader()
            writer.writerows({key: scrub(row[key]) for key in fields} for row in rows)
            output = stream.getvalue()
        encoded = output.encode()
        (dest / name).write_bytes(encoded)
        pin["exports"][name] = {"path": base + name, "source_sha256": hashlib.sha256(blob).hexdigest(),
                                "import_sha256": hashlib.sha256(encoded).hexdigest(), "rows": len(rows)}
    (dest / "provenance.json").write_text(json.dumps(pin, indent=2) + "\n")


if __name__ == "__main__":
    main()

# check-test-ratchet v1
"""Test-suite ratchet: what the rebuilt v2 test suite may not contain.

WHY THIS EXISTS. The legacy suite under tests/testthat/ grew one file per
tracker ticket, pinned help-page and design-doc prose, and reached into the
package's internals with `:::`. The v2 suite under tests/testthat-v2/ and
tests/spec/ replaces it (_scratch test-refactor spec, sections 2 and 6), and
this keeps those habits out of it from the first file (ROBO-ackuvkaa).

WHAT IT REFUSES under tests/testthat-v2/ (blocking, exit 1):

1. [fp-id-filename] An R file whose name ends in a tracker-style suffix:
   `-<eight lowercase letters>.R` unless the word is in the [words]
   allowlist (test-engine-dispatch.R passes, test-foo-ndiuemji.R does not),
   or a milestone suffix `-r<digits>.R`.
2. [fp-id-text] A tracker ID (`ROBO-abcdefgh`, any upper-case prefix, since
   the fleet's trackers use many) anywhere in the file text, comments and
   strings included, unless the eight letters are an English word in the
   [words] allowlist (`URL-boundary`, `AI-specific`). Every v2 test cites its
   normative source (an RFC clause, vendor documentation, a dated probe)
   instead. This rule also covers every text file under tests/spec/.
3. [rd-read] A call that renders or parses help pages: Rd2txt, Rd2HTML,
   Rd2latex, parse_Rd, Rd_db.
4. [doc-read] A read call (readLines, readRDS, readChar, readBin, scan,
   file, fread, read.*, read_*) whose arguments hold a string naming a
   `design/` or `man/` path, or a variable assigned such a string in the
   same file. A string that only names a design doc, such as an expected
   `policy_source = "design/engine-profiles.md#status-policy"` value, and a
   comment mentioning one, are not reads and pass.
5. [namespace] A `pkg:::name` call not in the [namespace] allowlist, a
   getFromNamespace() call (allowed when its literal name and package form
   an allowlisted pkg:::name), and any asNamespace() call.

Known gap: test_dir(package =) runs each test in an environment whose parent
is the package namespace, so a v2 test can still call an internal by its bare
name. Only the explicit routes above are caught.

The same rules run over tests/testthat/ as warnings: counts are printed
beside the [legacy-baseline] counts and never change the exit status.

Comments and string contents are masked before the call rules run, so a call
named inside a comment or a string is not a call. R raw strings
(r"(...)") are understood. CRLF files read the same as LF files.

    python3 scripts/check-test-ratchet.py              # from the repo root
    python3 scripts/check-test-ratchet.py --root DIR   # another checkout
    python3 scripts/check-test-ratchet.py --verbose    # list legacy findings
    python3 scripts/check-test-ratchet.py --self-test  # positive/negative cases

Exit status: 0 when tests/testthat-v2/ and tests/spec/ are clean, 1 on any
finding there (or a failed self-test), 2 when the allowlist cannot be read or
the arguments are wrong. Stdlib only.
"""

from __future__ import annotations

import re
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

ALLOW_FILE = Path("scripts/check-test-ratchet-allow.txt")
V2_DIR = Path("tests/testthat-v2")
SPEC_DIR = Path("tests/spec")
LEGACY_DIR = Path("tests/testthat")

RULES = ("fp-id-filename", "fp-id-text", "rd-read", "doc-read", "namespace")

SUFFIX_RE = re.compile(r"-([a-z]{8})\.[Rr]$")
MILESTONE_RE = re.compile(r"-r[0-9]+\.[Rr]$")
FP_ID_RE = re.compile(r"\b[A-Z][A-Z0-9]+-([a-z]{8})\b")
RD_RE = re.compile(r"(?<![\w.])(Rd2txt|Rd2HTML|Rd2latex|parse_Rd|Rd_db)\s*\(")
READ_RE = re.compile(
    r"(?<![\w.])(readLines|readRDS|readChar|readBin|scan|file|fread"
    r"|read\.[\w.]+|read_\w+)\s*\("
)
DOC_PATH_RE = re.compile(r"(?:^|[/\\])(?:design|man)(?:[/\\]|$)")
TRIPLE_COLON_RE = re.compile(r"(?<![\w.])([A-Za-z][\w.]*):::(`[^`]+`|[\w.]+)")
GET_NS_RE = re.compile(r"(?<![\w.])getFromNamespace\s*\(")
AS_NS_RE = re.compile(r"(?<![\w.])asNamespace\s*\(")
ASSIGN_RE = re.compile(
    r"(?<![\w.])([A-Za-z.][\w.]*)\s*(?:<<-|<-|=(?!=))"
)
RAW_OPEN_RE = re.compile(r"[rR](['\"])(-*)([(\[{])")
RAW_CLOSE = {"(": ")", "[": "]", "{": "}"}


@dataclass(frozen=True)
class Finding:
    path: str
    line: int
    rule: str
    detail: str

    def text(self) -> str:
        return f"{self.path}:{self.line}: [{self.rule}] {self.detail}"


@dataclass
class Allow:
    namespace: set[str]
    words: set[str]
    legacy_baseline: dict[str, int]


@dataclass(frozen=True)
class Literal:
    start: int
    end: int
    value: str


def read_allow(path: Path) -> Allow:
    allow = Allow(set(), set(), {})
    section = None
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            continue
        if section == "namespace":
            allow.namespace.add(line)
        elif section == "words":
            allow.words.add(line)
        elif section == "legacy-baseline":
            rule, _, count = line.partition(" ")
            allow.legacy_baseline[rule] = int(count)
        else:
            raise ValueError(f"{path}: entry outside a known section: {raw!r}")
    return allow


def lex(src: str) -> tuple[str, list[Literal]]:
    """Mask comments and string contents with spaces (newlines kept).

    Returns the masked code and the string literals with their offsets.
    """
    out = list(src)
    literals: list[Literal] = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c == "#":
            while i < n and src[i] != "\n":
                out[i] = " "
                i += 1
            continue
        if c in "rR" and (i == 0 or not (src[i - 1].isalnum() or src[i - 1] in "._")):
            m = RAW_OPEN_RE.match(src, i)
            if m:
                close = RAW_CLOSE[m.group(3)] + m.group(2) + m.group(1)
                body_start = m.end()
                end = src.find(close, body_start)
                end = n if end < 0 else end
                literals.append(Literal(i, end + len(close), src[body_start:end]))
                for j in range(body_start, end):
                    if src[j] != "\n":
                        out[j] = " "
                i = min(n, end + len(close))
                continue
        if c in "\"'":
            j = i + 1
            while j < n and src[j] != c:
                j += 2 if src[j] == "\\" else 1
            end = min(j, n)
            literals.append(Literal(i, end + 1, src[i + 1:end]))
            for k in range(i + 1, end):
                if src[k] != "\n":
                    out[k] = " "
            i = end + 1
            continue
        if c == "`":
            j = src.find("`", i + 1)
            i = n if j < 0 else j + 1
            continue
        i += 1
    return "".join(out), literals


def close_paren(code: str, open_at: int) -> int:
    """Offset of the parenthesis closing the one at open_at (masked code)."""
    depth = 0
    for k in range(open_at, len(code)):
        if code[k] == "(":
            depth += 1
        elif code[k] == ")":
            depth -= 1
            if depth == 0:
                return k
    return len(code)


def line_of(src: str, offset: int) -> int:
    return src.count("\n", 0, offset) + 1


def literals_in(literals: list[Literal], start: int, end: int) -> list[Literal]:
    return [lit for lit in literals if lit.start >= start and lit.end <= end + 1]


def statement_end(code: str, start: int) -> int:
    """End of the expression starting at start: the line end, extended
    while parentheses opened after start are still open."""
    depth = 0
    for k in range(start, len(code)):
        ch = code[k]
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
            if depth < 0:
                return k
        elif ch == "\n" and depth <= 0:
            return k
    return len(code)


def doc_paths(literals: list[Literal]) -> list[str]:
    return [lit.value for lit in literals if DOC_PATH_RE.search(lit.value)]


def id_findings(rel: str, src: str, allow: Allow) -> list[Finding]:
    return [Finding(rel, line_of(src, m.start()), "fp-id-text",
                    f"tracker ID {m.group(0)}")
            for m in FP_ID_RE.finditer(src) if m.group(1) not in allow.words]


def check_r_text(rel: str, src: str, allow: Allow) -> list[Finding]:
    src = src.replace("\r\n", "\n").replace("\r", "\n")
    code, literals = lex(src)
    found: list[Finding] = []

    found += id_findings(rel, src, allow)

    for m in RD_RE.finditer(code):
        found.append(Finding(rel, line_of(src, m.start()), "rd-read",
                             f"{m.group(1)}() reads help-page prose"))

    tainted: dict[str, str] = {}
    for m in ASSIGN_RE.finditer(code):
        end = statement_end(code, m.end())
        paths = doc_paths(literals_in(literals, m.end(), end))
        if paths:
            tainted[m.group(1)] = paths[0]
    for m in READ_RE.finditer(code):
        open_at = m.end() - 1
        end = close_paren(code, open_at)
        paths = doc_paths(literals_in(literals, open_at, end))
        names = set(re.findall(r"[A-Za-z.][\w.]*", code[open_at:end]))
        via = sorted(names & tainted.keys())
        if paths:
            detail = f"{m.group(1)}() reads {paths[0]!r}"
        elif via:
            detail = f"{m.group(1)}() reads {via[0]} = {tainted[via[0]]!r}"
        else:
            continue
        found.append(Finding(rel, line_of(src, m.start()), "doc-read", detail))

    for m in TRIPLE_COLON_RE.finditer(code):
        key = f"{m.group(1)}:::{m.group(2).strip('`')}"
        if key not in allow.namespace:
            found.append(Finding(rel, line_of(src, m.start()), "namespace",
                                 f"{key} is not allowlisted"))
    for m in GET_NS_RE.finditer(code):
        open_at = m.end() - 1
        args = literals_in(literals, open_at, close_paren(code, open_at))
        key = (f"{args[1].value}:::{args[0].value}" if len(args) >= 2
               else "getFromNamespace(...)")
        if key not in allow.namespace:
            found.append(Finding(rel, line_of(src, m.start()), "namespace",
                                 f"getFromNamespace: {key} is not allowlisted"))
    for m in AS_NS_RE.finditer(code):
        found.append(Finding(rel, line_of(src, m.start()), "namespace",
                             "asNamespace() reaches package internals"))
    return found


def check_name(rel: str, allow: Allow) -> list[Finding]:
    name = Path(rel).name
    m = SUFFIX_RE.search(name)
    if m and m.group(1) not in allow.words:
        return [Finding(rel, 0, "fp-id-filename",
                        f"suffix -{m.group(1)} reads as a tracker ID")]
    if MILESTONE_RE.search(name):
        return [Finding(rel, 0, "fp-id-filename", "milestone suffix")]
    return []


def is_r(path: Path) -> bool:
    return path.suffix in (".R", ".r")


def read_text(path: Path) -> str:
    return path.read_bytes().decode("utf-8", errors="replace")


def scan_tree(root: Path, rel_dir: Path, allow: Allow,
              r_only: bool) -> list[Finding]:
    found: list[Finding] = []
    base = root / rel_dir
    if not base.is_dir():
        return found
    for path in sorted(p for p in base.rglob("*") if p.is_file()):
        rel = path.relative_to(root).as_posix()
        if is_r(path):
            found += check_name(rel, allow)
            found += check_r_text(rel, read_text(path), allow)
        elif not r_only:
            found += id_findings(rel, read_text(path), allow)
    return found


def run(root: Path, allow: Allow, verbose: bool, out=sys.stdout) -> int:
    blocking = (scan_tree(root, V2_DIR, allow, r_only=False)
                + scan_tree(root, SPEC_DIR, allow, r_only=False))
    legacy = scan_tree(root, LEGACY_DIR, allow, r_only=True)

    counts = {rule: 0 for rule in RULES}
    for f in legacy:
        counts[f.rule] += 1
    summary = ", ".join(
        f"{rule} {counts[rule]}"
        + (f" (baseline {allow.legacy_baseline[rule]})"
           if rule in allow.legacy_baseline else "")
        for rule in RULES)
    print(f"test-ratchet: legacy {LEGACY_DIR}/ (warn only): {summary}",
          file=out)
    if verbose:
        for f in legacy:
            print(f"  warning: {f.text()}", file=out)

    for f in blocking:
        print(f.text(), file=out)
    if blocking:
        print(f"test-ratchet: {len(blocking)} finding(s) in {V2_DIR}/ or "
              f"{SPEC_DIR}/; see scripts/check-test-ratchet.py", file=out)
        return 1
    print(f"test-ratchet: {V2_DIR}/ and {SPEC_DIR}/ clean", file=out)
    return 0


# --- self-test (positive + negative coverage, executable) --------------------

SELF_ALLOW = """\
[namespace]
robotstxtr:::verify_bing_corpus
[words]
dispatch  # comment after an entry
sniffing
specific
[legacy-baseline]
namespace 3
"""

# (file name under tests/testthat-v2/, content, expected rules)
CASES: list[tuple[str, str, list[str]]] = [
    # must fail
    ("test-foo-ndiuemji.R", "x <- 1\n", ["fp-id-filename"]),
    ("test-matcher-r9.R", "x <- 1\n", ["fp-id-filename"]),
    ("test-title.R", 'test_that("ROBO-abcdefgh holds", {})\n', ["fp-id-text"]),
    ("test-comment-id.R", "# see SEOR-abcdefgh\n", ["fp-id-text"]),
    ("test-rd.R", "tools::Rd2txt(rd, out = tf)\n", ["rd-read"]),
    ("test-doc.R", 'readLines("design/engine-profiles.md")\n', ["doc-read"]),
    ("test-doc-path.R",
     'p <- file.path("..", "..", "design", "x.md")\n'
     "body <- paste(readLines(p), collapse = \"\\n\")\n", ["doc-read"]),
    ("test-man.R", 'x <- brio::read_lines("man/robots_fetch.Rd")\n',
     ["doc-read"]),
    ("test-int.R", "robotstxtr:::some_internal()\n", ["namespace"]),
    ("test-int-tick.R", "robotstxtr:::`some internal`()\n",
     ["namespace"]),
    ("test-gfn.R", 'f <- getFromNamespace("x", "robotstxtr")\n',
     ["namespace"]),
    ("test-asns.R", 'f <- get("x", envir = asNamespace("robotstxtr"))\n',
     ["namespace"]),
    ("test-crlf.R", "x <- 1\r\nrobotstxtr:::hidden()\r\n", ["namespace"]),
    ("test-raw.R", 'x <- r"-(a )" b)-"\nrobotstxtr:::hidden()\n',
     ["namespace"]),
    # must pass
    ("test-engine-dispatch.R", "x <- 1\n", []),
    ("test-body-sniffing.R", "x <- 1\n", []),
    ("test-exports.R", "x <- 1\n", []),
    ("test-policy.R",
     'expect_identical(\n  x$policy_source,\n'
     '  "design/engine-profiles.md#status-policy"\n)\n', []),
    ("test-policy-list.R",
     'want <- list(policy_source = "design/engine-profiles.md#s")\n'
     "expect_identical(got, want)\n", []),
    ("test-comment.R", "# design/engine-profiles.md explains this\nx <- 1\n",
     []),
    ("test-comment-call.R", "# robotstxtr:::hidden() and Rd2txt(x)\n", []),
    ("test-string-call.R", 'x <- "robotstxtr:::hidden() Rd2txt("\n', []),
    ("test-allowed.R", "robotstxtr:::verify_bing_corpus(dir)\n", []),
    ("test-allowed-gfn.R",
     'f <- getFromNamespace("verify_bing_corpus", "robotstxtr")\n', []),
    ("test-readlines-ok.R", 'x <- readLines(test_path("fixtures", "a.txt"))\n',
     []),
    ("test-pkgref.R", "x <- robotstxtr::robots_fetch\n", []),
    ("test-rfc.R", '# RFC 9309 section 2.2.2; UTF-8\ntest_that("a", {})\n',
     []),
    ("test-english.R", 'test_that("HTTP-specific status", {})\n', []),
    ("test-not-english.R", 'test_that("HTTP-spexific status", {})\n',
     ["fp-id-text"]),
    ("test-loop.R",
     'for (k in ks) test_that(sprintf("case %s", k), {\n'
     "  expect_true(TRUE)\n})\n", []),
]


def self_test() -> None:
    failures: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / ALLOW_FILE).parent.mkdir(parents=True)
        (root / ALLOW_FILE).write_text(SELF_ALLOW, encoding="utf-8")
        allow = read_allow(root / ALLOW_FILE)
        if allow.legacy_baseline != {"namespace": 3} or \
                "dispatch" not in allow.words:
            failures.append(f"allowlist parse: {allow}")

        v2 = root / V2_DIR
        v2.mkdir(parents=True)
        for name, content, want in CASES:
            path = v2 / name
            path.write_bytes(content.encode("utf-8"))
            rel = path.relative_to(root).as_posix()
            got = sorted({f.rule for f in check_name(rel, allow)
                          + check_r_text(rel, content, allow)})
            if got != sorted(want):
                failures.append(f"{name}: expected {sorted(want)}, got {got}")
            path.unlink()

        # line numbers count LF and CRLF alike
        crlf = check_r_text("t.R", "a <- 1\r\n\r\nrobotstxtr:::h()\r\n", allow)
        if [f.line for f in crlf] != [3]:
            failures.append(f"CRLF line number: expected [3], got {crlf}")

        # a non-R file under tests/spec/ is checked for tracker IDs only
        spec = root / SPEC_DIR
        spec.mkdir(parents=True)
        (spec / "cases.jsonl").write_text('{"id": "ROBO-abcdefgh"}\n',
                                          encoding="utf-8")
        sink = _Sink()
        if run(root, allow, verbose=False, out=sink) != 1:
            failures.append("tests/spec tracker ID: expected exit 1")
        (spec / "cases.jsonl").unlink()

        # the clean tree exits 0
        (v2 / "test-engine-dispatch.R").write_text("x <- 1\n", encoding="utf-8")
        sink = _Sink()
        if run(root, allow, verbose=False, out=sink) != 0:
            failures.append(f"clean v2 tree: expected exit 0: {sink.text}")

        # the same violations under tests/testthat/ warn and exit 0
        legacy = root / LEGACY_DIR
        legacy.mkdir(parents=True)
        bad = [(n, c) for n, c, w in CASES if w]
        for name, content in bad:
            (legacy / name).write_bytes(content.encode("utf-8"))
        sink = _Sink()
        status = run(root, allow, verbose=True, out=sink)
        if status != 0:
            failures.append(f"legacy violations: expected exit 0, got {status}")
        if "namespace 6 (baseline 3)" not in sink.text:
            failures.append(f"legacy counts: {sink.text.splitlines()[0]}")
        if sink.text.count("  warning: ") != len(bad):
            failures.append("legacy --verbose: expected one warning per case")

    if failures:
        for f in failures:
            print(f"self-test FAILED: {f}", file=sys.stderr)
        raise SystemExit(1)
    positive = sum(1 for _, _, w in CASES if not w)
    print(f"check-test-ratchet self-test: PASS ({positive} positive + "
          f"{len(CASES) - positive} negative cases, plus tree runs)")


class _Sink:
    def __init__(self) -> None:
        self.text = ""

    def write(self, s: str) -> None:
        self.text += s


def main(argv: list[str]) -> int:
    if argv == ["--self-test"]:
        self_test()
        return 0
    root = Path(".")
    verbose = False
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == "--verbose":
            verbose = True
        elif arg == "--root" and args:
            root = Path(args.pop(0))
        else:
            print("usage: check-test-ratchet.py [--root DIR] [--verbose] "
                  "| --self-test", file=sys.stderr)
            return 2
    try:
        allow = read_allow(root / ALLOW_FILE)
    except (OSError, ValueError) as err:
        print(f"check-test-ratchet: cannot read the allowlist: {err}",
              file=sys.stderr)
        return 2
    return run(root, allow, verbose)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

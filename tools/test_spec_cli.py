"""Black-box checks for tools/spec.R. Run from the checkout root."""
import copy
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

import replay

PILOT = "group-boundaries"
INPUT = "stacked-agents-crawl-delay-bingbot"


class SpecCliTest(unittest.TestCase):
    def setUp(self):
        Path("tmp").mkdir(exist_ok=True)
        sandbox = tempfile.TemporaryDirectory(prefix="spec cli ", dir="tmp")
        self.addCleanup(sandbox.cleanup)
        self.root = Path(sandbox.name).resolve()
        (self.root / "tools").mkdir()
        for name in ("spec.R", "spec_cli.py", "replay.py"):
            shutil.copyfile(Path("tools") / name, self.root / "tools" / name)
        for name in ("R", "src", "DESCRIPTION", "NAMESPACE"):
            (self.root / name).symlink_to(Path(name).resolve())
        (self.root / "inst").mkdir()
        (self.root / "inst/extdata").symlink_to(Path("inst/extdata").resolve())
        spec = self.root / "tests/spec"
        self.modules = spec / "families"
        self.modules.mkdir(parents=True)
        for name in ("compliance.jsonl", "adapter.R"):
            shutil.copyfile(replay.SPEC / name, spec / name)
        self.pilot = replay.decode((replay.SPEC / "families" / f"{PILOT}.json").read_bytes())

    def write(self, family):
        path = self.modules / (family["family"] + ".json")
        path.write_text(json.dumps(family), encoding="utf-8")
        return path

    def cli(self, *args, success=False):
        result = subprocess.run(["Rscript", "--vanilla", "tools/spec.R", *args],
                                cwd=self.root, capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def test_selectors(self):
        self.assertIn("no family modules", self.cli("render", "--check"))
        self.write(self.pilot)
        self.assertIn("unknown input", self.cli("explain", INPUT + "-absent"))
        self.assertIn("unknown family", self.cli("test", "--family", "../" + PILOT))
        self.assertIn("--family", self.cli("test", "--fam", PILOT))
        self.assertIn("--check", self.cli("render"))
        self.assertIn("invalid choice", self.cli("unknown"))

    def test_render_discovers_modules_and_checks_links(self):
        path = self.write(self.pilot)
        original = path.read_bytes()
        first = self.cli("render", "--check", success=True)
        self.assertEqual(first, self.cli("render", "--check", success=True))
        second = dict(self.pilot, family="second")
        self.write(second)
        self.assertNotEqual(first, self.cli("render", "--check", success=True))
        self.assertEqual(path.read_bytes(), original)
        self.assertEqual(list((self.root / "tmp").iterdir()), [])
        second["cases"][0]["source"] = "stale-evidence"
        self.write(second)
        self.assertIn("stale-evidence", self.cli("render", "--check"))
        self.assertIn("stale-evidence", self.cli("test", "--family", "second"))
        self.write(dict(self.pilot, family="second", input="missing"))
        self.assertIn("source ID", self.cli("render", "--check"))

    def test_explain_scores_each_discovered_module_and_fails_a_wrong_line(self):
        self.write(self.pilot)
        # On /public only the groups differ. Exclude Bing inventory so the
        # unscored groups returned by the adapter cannot imply a difference.
        public = copy.deepcopy(self.pilot)
        public["family"] = "public-only"
        public["variants"] = [v for v in public["variants"] if v["id"] == "public"]
        public["cases"] = [c for c in public["cases"] if c["variant"] == "public"]
        public["profiles"]["bing"]["inventory"] = False
        for case in public["cases"]:
            if case["reader"] == "bing":
                del case["groups"]
        self.write(public)

        # Mismatches on both sides of passing families in filename order.
        second = dict(self.pilot, family="second")
        second["cases"][1]["matched_line"] = 3
        self.write(dict(second, family="first"))
        self.write(second)
        output = self.cli("explain", INPUT)
        for fragment in (
            "group-boundaries v1 explanation: 12 passed", "families/second.json",
            "Rscript tools/spec.R explain " + INPUT, "2 @21 b'Crawl-delay: 10\\n'",
            "robotstxtr::robots_evaluate_text_v1", "opaque", "Bing Webmaster Tester",
            'original decision: bing="allow", google="disallow"',
            "matched_line: expected 3, actual 4 [local]",
            "First observable difference from expectations: original/google matched_line",
            "first: original/google matched_line", "second: original/google matched_line",
            "public-only v1 explanation: 3 passed", "groups: outside profile scope",
            "First observed reader difference: none in comparable fields",
        ):
            self.assertIn(fragment, output)


if __name__ == "__main__":
    unittest.main()

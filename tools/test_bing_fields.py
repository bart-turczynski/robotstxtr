"""Run against bing-token-fields adapter responses on stdin."""
from contextlib import redirect_stdout
import copy
import io
import itertools
import sys
import unittest

import replay


class BingFieldsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.family, cls.requests = replay.load(replay.SPEC, "bing-token-fields")
        cls.actual = list(replay.rows(sys.stdin.buffer.read()))

    def check(self, rows, scope="explanation"):
        return replay.compare(self.family, self.requests, rows, scope)

    def test_exact_inputs(self):
        tokens = ("bingbot", "adidxbot", "OtherBot")
        fields = ("Disallow", "Disalow", "Dissallow")
        prefix = "".join(f"User-agent: {t}\n" for t in tokens)
        self.assertEqual(len(self.requests), 9)
        for req, (field, token) in zip(self.requests.values(), itertools.product(fields, tokens)):
            self.assertEqual(req, dict(version="1", id=req["id"], reader="bing", token=token,
                                       recipe="rfc3986", url="https://example.com/x",
                                       body_hex=(prefix + field + ": /x\n").encode().hex()))
        with redirect_stdout(io.StringIO()) as output:
            replay.render(self.family, self.requests)
        page = output.getvalue()
        self.assertEqual(page.count("robots_evaluate_text_v1("), 9)
        self.assertIn("Reading | Selected | Rules", page)

    def test_same_verdict_wrong_inventory(self):
        self.assertEqual(self.check(reversed(self.actual)), [])
        rows = copy.deepcopy(self.actual)
        by_body = {self.requests[r["id"]]["body_hex"]: r for r in rows
                   if self.requests[r["id"]]["token"] == "bingbot"}
        for row in rows:
            cached = by_body[self.requests[row["id"]]["body_hex"]]
            # Leave even the reading label correct. Only the inventory lies.
            for key in ("groups", "selected", "rules"):
                row[key] = cached[key]
        self.assertEqual(self.check(rows, "decision"), [])
        errors = self.check(rows)
        self.assertEqual(len(errors), 6)
        for variant in ("disalow-otherbot", "dissallow-otherbot", "dissallow-adidxbot"):
            for field in ("groups", "rules"):
                self.assertTrue(any(e.startswith(f"{variant}/bing {field}:") for e in errors))

    def test_independent_mutations(self):
        rows = copy.deepcopy(self.actual)
        row = rows[0]
        row["decision"] = "allow" if row["decision"] == "disallow" else "disallow"
        for scope in ("decision", "explanation"):
            self.assertEqual(len(self.check(rows, scope)), 1)
        for field in ("reading", "selected", "rules", "matched_line"):
            rows = copy.deepcopy(self.actual)
            for value in (None, "unsupported"):
                rows[0][field] = value
                if value is None:
                    del rows[0][field]
                self.assertEqual(self.check(rows, "decision"), [])
                self.assertEqual(len(self.check(rows)), 1)

    def test_rule_hex_is_compared_as_bytes(self):
        rows = copy.deepcopy(self.actual)
        rule = next(row["rules"][0] for row in rows if row["rules"])
        rule[2] = "2F78"
        self.assertEqual(self.check(rows), [])
        for value in ("2f79", "2f 78", "2f7", "2g78", None):
            rule[2] = value
            self.assertEqual(self.check(rows, "decision"), [])
            self.assertEqual(len(self.check(rows)), 1)

    def test_required_assertions(self):
        for key in ("reading", "rules", "selected"):
            family = copy.deepcopy(self.family)
            del family["cases"][0][key]
            with self.assertRaises(ValueError):
                replay.prepare(family, family["document"])


if __name__ == "__main__":
    unittest.main()

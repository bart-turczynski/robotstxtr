"""Run against the pilot adapter's actual JSONL on stdin."""
import copy
import io
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch
import sys

import replay


class ReplayTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.changes = replay.decode((replay.SPEC / "replay-mutations.json").read_bytes())
        cls.family, cls.requests = replay.load(replay.SPEC, cls.changes["family"])
        cls.actual = list(replay.rows(sys.stdin.buffer.read()))

    def check(self, responses, scope="explanation"):
        return replay.compare(self.family, self.requests, responses, scope)

    def test_scopes(self):
        self.assertEqual(self.check(reversed(self.actual)), [])
        self.assertEqual(self.check(self.actual, "decision"), [])
        only = [{k: row[k] for k in ("version", "id", "decision")} for row in self.actual]
        self.assertEqual(self.check(only, "decision"), [])
        self.assertTrue(self.check(only))
        rid, = [rid for rid, case in zip(self.requests, self.family["cases"])
                if all(case[k] == self.changes[k] for k in ("variant", "reader"))]
        for mutation in self.changes["mutations"]:
            with self.subTest(mutation["name"]):
                rows = copy.deepcopy(self.actual)
                row, = [row for row in rows if row["id"] == rid]
                row.update(mutation.get("set", {}))
                if "omit" in mutation:
                    del row[mutation["omit"]]
                self.assertEqual(bool(self.check(rows, "decision")), mutation["fails"] == "decision")
                self.assertTrue(self.check(rows))

    def test_null_group_token(self):
        case = dict(self.family["cases"][0], group_token=None)
        profile = self.family["profiles"][case["reader"]]
        replay.validate_case(case, profile)
        with self.assertRaises(ValueError):
            replay.validate_case(dict(case, group_token=""), profile)

    def test_invalid_before_dispatch(self):
        for problem in ("decision", "matched_line", "group_token", "duplicate", "missing", "empty"):
            with self.subTest(problem), patch.object(replay.subprocess, "run") as run:
                family = copy.deepcopy(self.family)
                cases = family["cases"]
                if problem == "duplicate":
                    cases.append(cases[0])
                elif problem == "missing":
                    cases.pop()
                elif problem == "empty":
                    cases.clear()
                else:
                    del cases[0][problem]
                with patch.object(sys, "argv", ["replay.py", "verify", "adapter"]), \
                     patch.object(replay, "decode", side_effect=[family] + self.sources()), \
                     self.assertRaises(ValueError):
                    replay.main()
                run.assert_not_called()

    @staticmethod
    def sources():
        return list(replay.rows((replay.SPEC / "compliance.jsonl").read_bytes()))

    def test_wire(self):
        extra = dict(self.actual[0], id="extra")
        for rows in ([], self.actual[:-1], self.actual * 2, self.actual + [extra]):
            with self.assertRaises(ValueError):
                self.check(rows)
        for raw in (b"\xff", b'{"a":NaN}', b'{"id":"a","id":"b"}', b'{"a":"\xff"}',
                    b'{"a":"\\ud800"}', b'{} \n\n', b'[]'):
            with self.assertRaises(ValueError):
                list(replay.rows(raw))
        self.assertEqual(replay.body_bytes("00FF800d0a"), b"\x00\xff\x80\r\n")
        self.assertEqual(replay.body_bytes(""), b"")
        for value in (None, 10, "a", "0g", "00 ", "ff\n"):
            with self.assertRaises(ValueError):
                replay.body_bytes(value)

    def test_saved_responses_require_the_same_inputs(self):
        source, = [s for s in self.sources() if s["id"] == self.family["input"]]
        changed = copy.deepcopy(self.family)
        changed["variants"][2]["url"] = source["target"]
        updated = copy.deepcopy(self.family)
        updated["profiles"]["bing"]["version"] = "2"
        for family in (changed, updated):
            requests = replay.prepare(family, source)
            for scope in ("decision", "explanation"):
                with self.assertRaisesRegex(ValueError, "unknown or duplicate response"):
                    replay.compare(family, requests, self.actual, scope)

    def test_inputs_and_render(self):
        self.assertEqual(len(self.requests), 12)
        for req in self.requests.values():
            self.assertEqual(set(req), {"version", "id", "reader", "token", "recipe",
                                        "body_hex", "url"})
        pages = []
        for _ in range(2):
            with redirect_stdout(io.StringIO()) as output:
                replay.render(self.family, self.requests)
            pages.append(output.getvalue())
        self.assertEqual(*pages)
        self.assertIn("robotstxtr::robots_evaluate_text_v1", pages[0])


if __name__ == "__main__":
    unittest.main()

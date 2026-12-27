"""Regression tests for the compatibility accounting. No network or Ruby required."""

from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
import unittest
import json

from report import counts, matched, summarize, total
from examples import pair, validate

files_under = runpy.run_path(str(Path(__file__).with_name("run")))["files_under"]
comparison = runpy.run_path(str(Path(__file__).with_name("compare")))


def result(*examples, status="complete", mspec="1.8.0"):
    return {"version": "3.4.0", "runtime": "0.4.0", "mspec": mspec, "status": status,
            "examples": [[name, outcome, n, ""] for name, outcome, n in examples]}


class AccountingTest(unittest.TestCase):
    def test_published_examples_pair_occurrences_and_remove_diagnostics(self):
        blood = result(("x", "skip", 0), ("x", "pass", 1), ("y", "fail", 2))
        blood["examples"][-1][3] = "private exception"
        ruby = result(("z", "pass", 1), ("x", "pass", 1), ("x", "pass", 1))
        table = pair({"blood-ruby": blood, "ruby": ruby})
        self.assertEqual(table, [["x", 1, ["skip", 0], ["pass", 1]], ["x", 2, ["pass", 1], ["pass", 1]],
                                 ["y", 1, ["fail", 2], None], ["z", 1, None, ["pass", 1]]])
        expected = {"f": {"blood-ruby": counts(blood), "ruby": counts(ruby), "shared": 1}}
        validate({"f": table}, expected)
        with self.assertRaises(ValueError):
            validate({"f": table[:-1]}, expected)
        # Same per-engine totals, but the matching pair has been broken.
        table[1][3], table[3][3] = ["pass", 2], ["pass", 0]
        with self.assertRaises(ValueError):
            validate({"f": table}, expected)

    def test_incomplete_files_never_produce_shared_passes_in_the_explorer(self):
        blood = result(("ok", "pass", 1), status="load_error")
        ruby = result(("ok", "pass", 1))
        rows = {"f": pair({"blood-ruby": blood, "ruby": ruby})}
        expected = {"f": {"blood-ruby": counts(blood), "ruby": counts(ruby), "shared": 0}}
        validate(rows, expected)
        rows["f"][0][1] = 2
        with self.assertRaises(ValueError):
            validate(rows, expected)

    def test_same_name_needs_same_occurrence_and_positive_expectation_count(self):
        left = result(("one", "pass", 2), ("two", "pass", 1), ("repeat", "pass", 1),
                      ("repeat", "fail", 1), ("empty", "skip", 0))
        right = result(("two", "pass", 1), ("one", "pass", 3), ("repeat", "error", 0),
                       ("repeat", "pass", 1), ("empty", "skip", 0))
        self.assertEqual(matched(left, right), 1)
        self.assertEqual(matched(left, left), 3)
        self.assertEqual(matched(left, result(("one", "pass", 0))), 0)

    def test_file_error_preserves_observations_without_a_shared_pass(self):
        rows = {"language/check_spec.rb": result(("test", "pass", 1))}
        partial = {"language/check_spec.rb": result(("test", "pass", 1), status="load_error")}
        report = summarize({}, {"ruby": rows, "blood-ruby": partial})
        observed = report["summary"]["blood-ruby"]
        self.assertEqual(observed["pass"], 1)
        self.assertEqual(observed["load_error"], 1)
        self.assertEqual(observed["incomplete"], 1)
        self.assertEqual(report["summary"]["shared"], 0)

    def test_guards_process_failures_and_skips_are_distinct(self):
        files = [result(), result(("one", "skip", 0)), result(("two", "error", 0), ("three", "fail", 1))]
        files.extend({"status": kind} for kind in ("signal", "timeout", "runner"))
        row = total(counts(r) for r in files)
        self.assertEqual([row[k] for k in ("files", "complete", "empty", "incomplete")], [6, 3, 1, 3])
        self.assertEqual([row[k] for k in ("pass", "executed", "skip", "expectations")], [0, 2, 1, 1])

    def test_bad_input_is_rejected(self):
        with self.assertRaises(ValueError):
            counts(result(("unfinished", "incomplete", 2)))
        with self.assertRaises(ValueError):
            counts({"status": "abandoned"})
        for streams in ({}, {"ruby": {}}, {"ruby": {"a": result()}, "blood-ruby": {"b": result()}},
                        {"ruby": {"a": result()}, "blood-ruby": {"a": result(mspec="2")}},
                        {"ruby": {"a": result(), "b": result(mspec="2")}}):
            with self.subTest(streams=streams), self.assertRaises(ValueError):
                summarize({}, streams)

    def test_one_engine_has_no_shared_totals(self):
        report = summarize({}, {"blood-ruby": {"core/hash/a_spec.rb": result(("x", "pass", 1))}})
        self.assertEqual(report["groups"]["core/hash"]["blood-ruby"]["pass"], 1)
        self.assertNotIn("shared", report["summary"])

    def test_reports_runner_failure_when_no_version_is_available(self):
        with self.assertRaisesRegex(ValueError, "spec.rb .*runner.*LocalJumpError"):
            summarize({}, {"blood-ruby": {"spec.rb": {"status": "runner", "detail": "LocalJumpError"}}})

    def test_compare_preserves_repeated_descriptions_and_checks_file_completion(self):
        meta = dict(image="ruby", sources={}, harness={}, timeout=1)
        a = {"x": result(("one", "pass", 2), ("one", "pass", 1)),
             "y": result(("lost", "pass", 1)), "unselected": result()}
        b = {"x": result(("one", "pass", 1), ("one", "pass", 1)), "y": {"status": "timeout"}}
        stats = comparison["compare"]((meta, a), (meta, b))
        self.assertEqual(stats["gained"], [("x", "one", 1, 1)])
        self.assertEqual(stats["lost"], [("x", "one", 1, 2), ("y", "lost", 1, 1)])
        self.assertEqual(stats["expectation_changes"], [("x", "one", 1, 2, 1)])
        self.assertEqual(stats["pass_delta"], dict(new_passes=0, lost_passes=1,
                                                  more_expectations=0, fewer_expectations=1))
        self.assertEqual(stats["interrupted"], [("y", "timeout")])
        for other in ((dict(meta, image="different"), b), (meta, {"unknown": result()})):
            with self.assertRaises(ValueError):
                comparison["compare"]((meta, a), other)

    def test_compare_separates_new_examples_and_higher_counts(self):
        meta = dict(sources={}, image="ruby", harness={}, timeout=12)
        a = {"x": result(("same", "pass", 1), ("same", "fail", 2))}
        b = {"x": result(("same", "pass", 2), ("same", "pass", 2))}
        stats = comparison["compare"]((meta, a), (meta, b))
        self.assertEqual(stats["pass_delta"], dict(new_passes=1, lost_passes=0,
                                                  more_expectations=1, fewer_expectations=0))
        self.assertEqual(stats["lost"], [("x", "same", 1, 1)])
        self.assertEqual(stats["gained"], [("x", "same", 1, 2), ("x", "same", 2, 2)])

    def test_compare_rejects_truncated_or_inconsistent_streams(self):
        with TemporaryDirectory() as d:
            root = Path(d)
            row = result(("one", "pass", 1))
            summary = summarize({}, {"blood-ruby": {"a": row}})
            (root / "summary.json").write_text(json.dumps(summary))
            line = json.dumps(["blood-ruby", "a", row]) + "\n"
            stream = root / "examples.jsonl"
            stream.write_text(line)
            self.assertIn("a", comparison["read_run"](root, "blood-ruby")[1])
            for content in ("", line * 2, line.replace('"pass"', '"fail"')):
                stream.write_text(content)
                with self.assertRaises(ValueError):
                    comparison["read_run"](root, "blood-ruby")

    def test_only_real_spec_files_in_supported_trees(self):
        with TemporaryDirectory() as d:
            root = Path(d)
            folder = root / "core/string"
            folder.mkdir(parents=True)
            (folder / "check_spec.rb").touch()
            (folder / "helper.rb").touch()
            self.assertEqual(files_under(root, "core"), ["core/string/check_spec.rb"])
            for bad in ("core/../core", "core/string/helper.rb", "optional", "/etc"):
                with self.subTest(bad=bad), self.assertRaises(SystemExit):
                    files_under(root, bad)


if __name__ == "__main__":
    unittest.main()

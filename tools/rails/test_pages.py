"""Check that published standalone timings can be rebuilt from every process."""

import copy
import unittest

from pages import PAIRS, ROOT, markdown, read, run_order, summarize, verify_pages


class PageResults(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = read(ROOT / "results/pages.json")

    def test_published(self):
        self.assertIn("All 756 responses matched", markdown(self.data))
        self.assertEqual(len(set(map(tuple, self.data["order"]))), 6)
        for engine in ("cruby", "previous", "blood-ruby"):
            self.assertGreater(self.data["summary"][engine]["cpu_ns"]["warm"], 0)

    def test_two_runtime_comparison_without_previous_build(self):
        data = copy.deepcopy(self.data)
        del data["sha256"]["previous"], data["summary"]["previous"], data["runs"]["previous"]
        data["order"] = run_order(False)
        for key, runs in data["runs"].items():
            del runs[PAIRS:]
            data["summary"][key] = summarize(runs)
        self.assertIn("All 336 responses matched", markdown(data))

    def test_previous_release_is_a_distinct_verified_build(self):
        for kind in ("digest", "version", "sqlite", "html", "fixtures"):
            with self.subTest(kind=kind):
                data = copy.deepcopy(self.data)
                if kind == "digest":
                    data["sha256"]["previous"] = data["sha256"]["bin/blood-ruby"]
                elif kind == "version":
                    data["summary"]["previous"]["version"] = data["summary"]["blood-ruby"]["version"]
                elif kind == "sqlite":
                    data["summary"]["previous"]["sqlite"] = "changed"
                elif kind == "fixtures":
                    del data["sha256"]["fixtures"]
                else:
                    data["runs"]["previous"][0]["signatures"]["/"][5] = "0" * 64
                with self.assertRaises(ValueError):
                    verify_pages(data)

    def test_matching_html_is_required(self):
        data = copy.deepcopy(self.data)
        data["runs"]["blood-ruby"][-1]["signatures"]["/issues"][5] = "0" * 64
        with self.assertRaisesRegex(ValueError, "Different HTML"):
            verify_pages(data)

    def test_reject_mixed_or_incomplete_runs(self):
        for kind in ("version", "order", "missing", "visibility", "cpu", "summary", "memory"):
            with self.subTest(kind=kind):
                data = copy.deepcopy(self.data)
                entry = data["runs"]["cruby"][-1]
                if kind == "version":
                    entry["version"] += " +different"
                elif kind == "order":
                    data["order"][-1].reverse()
                elif kind == "missing":
                    data["runs"]["blood-ruby"].pop()
                elif kind == "visibility":
                    entry["queries"].append(42)
                elif kind == "cpu":
                    entry["cpu_ns"]["/"].pop()
                elif kind == "summary":
                    data["summary"]["blood-ruby"]["ns"]["warm"] += 10
                elif kind == "memory":
                    entry["peak_rss_kib"] = 0
                with self.assertRaises(ValueError):
                    verify_pages(data)


if __name__ == "__main__":
    unittest.main()

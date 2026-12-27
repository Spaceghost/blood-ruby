"""Check that published standalone timings can be rebuilt from every process."""

import copy
import unittest

from pages import ENGINES, PAIRS, ROOT, markdown, read, verify_pages


class PageResults(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = read(ROOT / "results/pages.json")

    def test_published(self):
        self.assertIn("All 336 responses matched", markdown(self.data))
        self.assertEqual(len(self.data["order"]), PAIRS)
        for engine in ENGINES:
            self.assertGreater(self.data["summary"][engine]["cpu_ns"]["warm"], 0)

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

"""Validate previous-release comparisons without running a second interpreter."""
import unittest
from copy import deepcopy

from report import previous_report


class PairedSamples(unittest.TestCase):
    def setUp(self):
        self.cold = {
            "runs": 3, "rss_runs": 3, "repeat": 1,
            "versions": {"blood-ruby": "blood-ruby 0.12.0"},
            "executables_sha256": {"blood-ruby": "a" * 64},
            "samples": {"example": {"blood-ruby": {
                "wall_ms": [6, 7, 3], "cpu_ms": [5, 6, 2], "peak_kib": [2048] * 3,
            }}},
            "previous": {"version": "blood-ruby 0.11.0", "sha256": "b" * 64, "samples": {
                "example": {"wall_ms": [8, 7, 9], "cpu_ms": [7, 6, 8], "peak_kib": [1024] * 3},
            }},
        }
        self.batch = deepcopy(self.cold)
        self.batch.update(repeat=10, rss_runs=0)
        self.batch["samples"]["example"]["blood-ruby"].update(wall_ms=[12, 13, 10], peak_kib=[])
        self.batch["previous"]["samples"]["example"]["peak_kib"] = []

    def test_time_and_memory_changes(self):
        table = previous_report(self.cold, self.batch)
        self.assertIn("8.000 → 6.000 | -25.0%", table)
        self.assertIn("0.800 → 1.200 | +50.0%", table)
        self.assertIn("1.000 → 2.000 | +100.0%", table)

    def test_reject_incomplete_pairs(self):
        self.batch["previous"]["samples"]["example"]["cpu_ms"].pop()
        self.assertRaises(ValueError, previous_report, self.cold, self.batch)

    def test_reject_mixed_versions(self):
        self.cold["previous"]["sha256"] = "c" * 64
        self.assertRaises(ValueError, previous_report, self.cold, self.batch)

    def test_preserve_unpaired_report(self):
        self.assertEqual("", previous_report({}, {}))


if __name__ == "__main__":
    unittest.main()

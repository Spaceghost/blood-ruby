"""Exercise the warm VM comparison without requiring a Redmine installation."""
import unittest

from report import direct_summary, vm_comparison


class DirectComparison(unittest.TestCase):
    def setUp(self):
        runners = ["ruby", "previous", "blood-ruby", "blood-ruby+adapter"]
        rotated = runners[2:] + runners[:2]
        self.run_data = {
            "output": "ok", "iterations": 10,
            "warm_order": [runners, runners[::-1], rotated, rotated[::-1]],
            "processes": {
                name: {"process_ns": [1_000_000] * 3, "loops_ns": [n] * 12}
                for name, n in zip(runners, [20_000, 100_000, 70_000, 30_000])
            },
        }
        self.probe = {
            "direct": {"keys": self.run_data},
            "binary_sha256": "b" * 64,
            "previous": {"version": "blood-ruby 0.11.0", "sha256": "a" * 64},
        }

    def test_time_per_call_and_both_directions(self):
        for value, label in [(70_000, "-30.0%"), (120_000, "+20.0%")]:
            self.run_data["processes"]["blood-ruby"]["loops_ns"] = [value] * 12
            summary = direct_summary(self.probe)
            self.assertEqual(10, summary["keys"]["previous"]["call_us"])
            self.assertIn(label, vm_comparison({**self.probe, "summary": {"direct": summary}}))

    def test_missing_reference(self):
        del self.run_data["processes"]["previous"]
        self.assertRaises(ValueError, direct_summary, self.probe)

    def test_same_binary(self):
        self.probe["previous"]["sha256"] = self.probe["binary_sha256"]
        self.assertRaises(ValueError, direct_summary, self.probe)

    def test_short_series(self):
        self.run_data["processes"]["ruby"]["loops_ns"].pop()
        self.assertRaises(ValueError, direct_summary, self.probe)

    def test_zero_time(self):
        self.run_data["processes"]["blood-ruby+adapter"]["loops_ns"][0] = 0
        self.assertRaises(ValueError, direct_summary, self.probe)

    def test_order(self):
        self.run_data["warm_order"][3] = self.run_data["warm_order"][2]
        self.assertRaises(ValueError, direct_summary, self.probe)


if __name__ == "__main__":
    unittest.main()

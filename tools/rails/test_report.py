"""Exercise the warm VM comparison without requiring a Redmine installation."""
import json
import unittest

from report import controller_summary, direct_summary, vm_comparison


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

    def test_warm_cpu_time(self):
        for samples in self.run_data["processes"].values():
            samples["cpu_ns"] = [30_000, 90_000, 60_000, 30_000]
        self.assertEqual(1.5, direct_summary(self.probe)["keys"]["ruby"]["cpu_us"])
        self.run_data["processes"]["previous"]["cpu_ns"].pop()
        self.assertRaises(ValueError, direct_summary, self.probe)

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


class ControllerComparison(unittest.TestCase):
    def setUp(self):
        order = ["ruby", "blood-ruby"]
        self.run_data = {
            "warmup": 16, "iterations": 128, "rounds": 3,
            "warm_order": [order, order[::-1], order[::-1], order],
            "blood_preloads": ["rubygems", "monitor", "blood_ruby/concurrent_map"],
            "output": json.dumps([200, "application/json; charset=utf-8", '{"id":42,"status":"open"}']),
            "processes": {name: [[n] * 3 for _ in range(4)] for name, n in zip(order, [128_000, 384_000])},
        }

    def test_request_units(self):
        summary = controller_summary(self.run_data)
        self.assertEqual(1.0, summary["ruby"]["call_us"])
        self.assertEqual(3.0, summary["blood-ruby"]["call_us"])

    def test_cpu_time_uses_all_warm_requests(self):
        self.run_data["cpu_ns"] = {k: [768_000] * 4 for k in self.run_data["processes"]}
        self.assertEqual(2, controller_summary(self.run_data)["ruby"]["cpu_us"])
        self.run_data["cpu_ns"]["blood-ruby"] = []
        self.assertRaises(ValueError, controller_summary, self.run_data)

    def test_invalid_result(self):
        self.run_data["output"] = "[500]"
        self.assertRaises(ValueError, controller_summary, self.run_data)

    def test_short_series(self):
        self.run_data["processes"]["blood-ruby"][0].pop()
        self.assertRaises(ValueError, controller_summary, self.run_data)

    def test_order(self):
        self.run_data["warm_order"][0] = ["blood-ruby", "ruby"]
        self.assertRaises(ValueError, controller_summary, self.run_data)


if __name__ == "__main__":
    unittest.main()

"""Test the four-way Redmine comparison without running Rails."""

import unittest
from report import REQUEST_ORDER, ROUNDS, request_summary, pool_requests, attribute_summary


def fixtures():
    methods = {"stock": [], "text": ["underscore"], "yaml": ["yaml"], "adapter": ["underscore", "yaml"]}
    paths = [f"/{i}" for i in range(6)]
    return {mode: [
        dict(mode=mode, enabled=enabled, seed=27182 + i, slot=group.index(mode),
             ruby="ruby", redmine="redmine", rails="rails", sqlite="sqlite", fixtures={}, psych="5.2.2",
             signatures={key: [200, key, "tag digest"] for key in paths},
             boot_ns=10_000_000, yaml=dict(sha256="f" * 64, dumps=51, stringio_requires=0 if "yaml" in enabled else 51),
             samples={key: dict(ns=[(i + 1) * 1_000_000] * ROUNDS, allocations=[100] * ROUNDS) for key in paths})
        for i, group in enumerate(REQUEST_ORDER)] for mode, enabled in methods.items()}


class RequestTests(unittest.TestCase):
    def setUp(self):
        self.runs = fixtures()

    def test_attribute_replay(self):
        data = dict(calls=1_000, hits=700, repeats=20,
                    runs={name: dict(ns=[ns] * 6, allocations=[30_000] * 6)
                          for name, ns in zip(("stock", "tags", "adapter"), (80_000, 40_000, 25_000))})
        rows = attribute_summary(data)
        self.assertEqual(rows["adapter"]["allocations"], 1.5)
        self.assertEqual(rows["tags"]["speedup"], 2)
        for changes in ({"hits": 1_001}, {"repeats": 19}, {"runs": {}}):
            with self.assertRaises(ValueError):
                attribute_summary({**data, **changes})
        data["runs"]["tags"]["ns"].pop()
        with self.assertRaises(ValueError):
            attribute_summary(data)

    def test_balanced_order_and_medians(self):
        slots = set(self.runs)
        for slot in zip(*REQUEST_ORDER):
            self.assertEqual(set(slot), slots)
        self.assertEqual({pair for row in REQUEST_ORDER for pair in zip(row, row[1:])},
                         {(x, y) for x in slots for y in slots if x != y})
        row = request_summary(self.runs)["stock"]
        self.assertEqual(row["six_pages_ms"], 15)
        self.assertEqual(row["process_medians_ms"], [6, 12, 18, 24])

    def test_pool_validates_every_rotation_and_uses_all_rounds(self):
        def report(value):
            runs = fixtures()
            for mode in runs.values():
                for block in mode:
                    for page in block["samples"].values():
                        page["ns"] = [value * 1_000_000] * ROUNDS
            return dict(utc=str(value), cpu=3, cpu_model="test", sha256="build", gems={}, versions={},
                        lock_sha256="lock", runtime_commit="source", summary={"requests": request_summary(runs)},
                        samples={"requests": runs, "replay": {}})

        a, b = report(1), report(3)
        pooled = pool_requests([a, b])
        self.assertEqual(pooled["summary"]["requests"]["stock"]["six_pages_ms"], 12)
        self.assertEqual(len(pooled["samples"]["requests"]["adapter"]), 8)
        self.assertEqual(pooled["request_cycles"][1]["six_pages_ms"]["yaml"], 18)
        self.assertEqual(len(a["samples"]["requests"]["text"]), 4)
        for invalid in (a, dict(b, gems={"gem": "other"}), dict(b, cpu=4), dict(b, summary=a["summary"])):
            with self.assertRaises(ValueError):
                pool_requests([a, invalid])
        b["samples"]["requests"]["text"][0]["seed"] += 1
        with self.assertRaises(ValueError):
            pool_requests([a, b])

    def test_no_crossed_modes_or_missing_observations(self):
        for key, value in (("slot", -1), ("seed", 1), ("psych", "5.3.1"),
                           ("enabled", ["yaml"]), ("samples", {}), ("signatures", {})):
            with self.subTest(key=key), self.assertRaises(ValueError):
                runs = fixtures()
                runs["adapter"][1][key] = value
                request_summary(runs)

    def test_yaml_streams_and_lookup_counts_must_match(self):
        for key, value in (("sha256", "a" * 64), ("dumps", 50), ("stringio_requires", 51)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                runs = fixtures()
                runs["yaml"][1]["yaml"][key] = value
                request_summary(runs)


if __name__ == "__main__":
    unittest.main()

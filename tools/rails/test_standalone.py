import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from standalone import SUITES, collect, inventory


def suite(names, skip, assertions=4167):
    parts = ["Run options: --seed 42 --verbose", "", "# Running:"]
    for index, name in enumerate(names):
        if name in skip:
            parts.extend([name + " = 0.01 s = S", "", "Skipped:", name + " [test/example.rb:3]:"])
        else:
            warning = "warning: sample warning\n" if index == 0 else ""
            parts.append(name + " = " + warning + "0.01 s = .")
    parts.append(f"{len(names)} runs, {assertions} assertions, 0 failures, 0 errors, {len(skip)} skips")
    return "\n".join(parts) + "\n"


class StandaloneSuite(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.out = Path(directory.name)
        classes = list(SUITES)
        self.names = [classes[i % len(classes)] + f"#test_{i}" for i in range(1051)]
        self.skip = self.names[-3:]
        self.good = suite(self.names, self.skip)
        self.log = self.out / "vm-tests-blood-ruby.log"
        for engine, version in (("cruby", "ruby 3.4.13"), ("blood-ruby", "blood-ruby test")):
            stem = self.out / f"vm-tests-{engine}"
            stem.with_suffix(".log").write_text(self.good)
            stem.with_suffix(".version").write_text(version + "\n")
            stem.with_suffix(".sha256").write_text("123  binary\n")

    def run_report(self):
        with patch("standalone.manifest", return_value={"binary": "123"}):
            return collect(self.out, "fixture", None, None)

    def test_reordered_names_and_warnings(self):
        self.log.write_text(suite(self.names[::-1], self.skip))
        summary = self.run_report()["results"]["blood-ruby"]
        self.assertEqual(summary["tests"], 1051)
        self.assertEqual(summary["skipped"], sorted(self.skip))

    def test_different_results(self):
        for bad in [self.good.replace("4167 assertions", "4159 assertions"),
                    self.good.replace("test_3 ", "test_different "),
                    suite(self.names, self.names[:3]),
                    suite(self.names[1:], self.skip),
                    self.good.replace("0 failures", "1 failures"),
                    self.good.replace("0 errors", "1 errors"),
                    self.good.replace(" = S", " = .", 1),
                    self.good.replace("0.01 s = .", "", 1),
                    self.good.replace("--seed 42", "--seed 24")]:
            with self.subTest(), self.assertRaises(ValueError):
                self.log.write_text(bad)
                self.run_report()

    def test_both_runtimes_omit_a_file_or_repeat_a_test(self):
        for names in (self.names[:5], [*self.names, self.names[10]]):
            self.log.write_text(suite(names, []))
            with self.assertRaises(ValueError):
                inventory(self.log)

    def test_mixed_build_or_runtime(self):
        for suffix, data in [(".version", "ruby 3.4.13"), (".sha256", "456  binary")]:
            with self.subTest(suffix=suffix), self.assertRaises(ValueError):
                p = self.log.with_suffix(suffix)
                old = p.read_text()
                p.write_text(data)
                try:
                    self.run_report()
                finally:
                    p.write_text(old)

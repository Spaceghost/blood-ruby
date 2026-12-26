#!/usr/bin/env python3
"""Independently check the edit against the reports before a long render."""

import json
from pathlib import Path
import re
from statistics import median

root = Path(__file__).resolve().parents[1]
out = root / "film/out"
source = (out / "announcement.blood.txt").read_text()
story = json.loads((out / "announcement.json").read_text())
cues = (out / "announcement.vtt").read_text().strip().split("\n\n")
assert cues.pop(0) == "WEBVTT"
assert len(story) == len(cues) == 11
assert source.count("stage.layer_begin(") == len(story)
assert source.count("stage.video(") == len(story)
assert "stage.type_line(" not in source
assert "duration_ns: bloodshot.ms(40000)" in source
time = 0
for shot, cue in zip(story, cues):
    end = time + shot["seconds"]
    assert cue == f"00:00:{time:02}.000 --> 00:00:{end:02}.000\n{shot['line']}"
    assert f"sample.t_ns < bloodshot.ms({end * 1000})" in source
    time = end
assert time == 40


def report(name):
    return json.loads((root / f"results/{name}.json").read_text())


def labels(shot):
    start = sum(s["seconds"] for s in story[:shot]) * 1000
    code = source.split(f"let t = sample.t_ns - bloodshot.ms({start})", 1)[1].split("\n            }", 1)[0]
    return re.findall(r'r#"(.*?)"#', code)


for index, name, workload in [(4, "single", "startup"), (5, "batch", "fibonacci")]:
    report_data = report(name)
    card = labels(index)
    for engine in ("blood-ruby", "cruby", "mruby", "zruby"):
        values = report_data["samples"][workload][engine]["wall_ms"]
        assert len(values) == report_data["runs"]
        wall = median(values) / report_data["repeat"]
        assert any(re.fullmatch(r"\d+\.\d{3}", label) and abs(float(label) - wall) < 0.000501
                   for label in card), (workload, engine, wall, card)

app = report("redmine")
for name in ("underscore", "camelize", "blank?", "xml_name_escape"):
    samples = app["samples"]["replay"]
    assert samples["stock"][name]["outputs_sha256"] == samples["adapter"][name]["outputs_sha256"]
    ratio = app["summary"]["replay"][name]["speedup"]
    assert f"{ratio:.2f}x" in labels(7)
for name in ("stock", "adapter"):
    ms = app["summary"]["requests"][name]["six_pages_ms"]
    assert f"{ms:.2f} ms" in " ".join(labels(8))
assert f'{app["tests"]["adapter"]["tests"]:,}' in labels(8)
for key in ("blood-ruby", "cruby"):
    assert str(report("bootstrap")["totals"][key]["pass"]) in labels(9)
print("Verified cuts, captions, timing medians, replay equivalence, Rails and VM titles")

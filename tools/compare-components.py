#!/usr/bin/env python3
"""Run balanced pairs of Ruby processes, verify every sample, then combine reports."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
METHODS = ("pluralize", "singularize", "tableize", "classify", "dasherize",
           "underscore", "camelize", "humanize", "titleize", "parameterize",
           "interpolate", "interpolate_notice", "interpolate_long",
           "transliterate_ascii", "transliterate", "transliterate_decomposed", "transliterate_long",
           "parameterize_unicode", "parameterize_long",
           "truncate", "truncate_separator", "truncate_unicode", "remove", "remove!", "html_escape_once", "truncate_words",
           "truncate_words_omission", "truncate_words_separator", "truncate_words_long",
           "truncate_bytes_no_omission", "truncate_bytes_marker",
           "truncate_bytes", "squish", "squish!", "strip_heredoc", "blank?", "xml_name_escape", "xml_name_escape_unicode",
           "json_escape", "unwrapped_html_escape", "html_escape", "present?", "presence",
           "indent", "indent!", "truncate_bytes_unicode",
           "tidy_bytes", "tidy_bytes_unicode", "tidy_bytes_repair", "tidy_bytes_force",
           "stringify_keys", "symbolize_keys", "deep_dup", "to_query", "to_query_flat", "to_query_namespace",
           "deep_stringify_keys", "deep_symbolize_keys", "issue_card")
COMPOSITES = {"tableize": ("underscore", "pluralize"), "classify": ("singularize", "camelize"),
              "xml_name_escape_unicode": ("xml_name_escape",),
              "truncate_separator": ("truncate",), "truncate_unicode": ("truncate",),
              "truncate_words_omission": ("truncate_words",), "truncate_words_separator": ("truncate_words",),
              "truncate_words_long": ("truncate_words",), "truncate_bytes_no_omission": ("truncate_bytes",),
              "truncate_bytes_marker": ("truncate_bytes",),
              "truncate_bytes_unicode": ("truncate_bytes",), "present?": ("blank?",), "presence": ("blank?",),
              "tidy_bytes_repair": ("tidy_bytes",), "tidy_bytes_unicode": ("tidy_bytes",),
              "interpolate": ("interpolate_hash",), "interpolate_notice": ("interpolate_hash",),
              "interpolate_long": ("interpolate_hash",),
              "transliterate_ascii": ("transliterate",), "transliterate_decomposed": ("transliterate",),
              "transliterate_long": ("transliterate",), "parameterize_unicode": ("parameterize", "transliterate"),
              "parameterize_long": ("parameterize", "transliterate"),
              "tidy_bytes_force": ("tidy_bytes",),
              "to_query_flat": ("to_query",), "to_query_namespace": ("to_query",),
              "html_escape": ("unwrapped_html_escape",), "issue_card": ("parameterize", "truncate_words", "humanize", "camelize", "titleize")}
LABELS = {"ruby": "CRuby", "jruby": "JRuby", "truffleruby": "TruffleRuby"}


def check(ok, message):
    if not ok:
        raise ValueError(message)


def write(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def packaged_files(path):
    # RubyGems may keep an old cache archive after a forced local install.
    # Compare the files in the active installation with each package payload.
    with tarfile.open(path) as gem, tarfile.open(fileobj=gem.extractfile("data.tar.gz"), mode="r:gz") as data:
        results = {}
        for entry in data:
            check(entry.isfile() and not Path(entry.name).is_absolute() and ".." not in Path(entry.name).parts,
                  "Invalid component path")
            results[entry.name] = sha256(data.extractfile(entry).read()).hexdigest()
        check(results, "Empty component package")
        return results


def checkpoint_config(args, files):
    """Bind partial runs to the executable, inputs and measurement protocol."""
    root = args.redmine
    ruby = Path(shutil.which(args.ruby) or args.ruby).resolve()
    models = sorted(p.relative_to(root).as_posix() for p in (root / "app/models").rglob("*.rb"))
    tables = sorted(p.name for p in (root / "test/fixtures").glob("*.yml"))
    return {
        "driver": digest(Path(__file__)), "suite": digest(ROOT / "tools/benchmark-components.rb"),
        "binary": digest(ruby), "cpu": os.uname().machine, "affinity": args.cpus,
        "issues": digest(root / "test/fixtures/issues.yml"), "models": models, "tables": tables,
        "archives": {name: digest(ROOT / "pkg/components" / name) for name in files},
        "settings": {k: getattr(args, k) for k in ("version", "pairs", "calls", "warmup", "rounds", "all")},
    }


def save_checkpoint(path, config, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as tmp:
        json.dump({"config": config, "samples": samples}, tmp)
    os.replace(tmp.name, path)


def run(args):
    check(args.pairs >= 2 and args.pairs % 2 == 0, "Use an even number of pairs")
    check(min(args.warmup, args.calls, args.rounds) > 0, "All counts must be positive")
    modes = ["stock", "all" if args.all else "adapter"]
    runs = []
    env = dict(os.environ, CALLS=str(args.calls), WARMUP=str(args.warmup), ROUNDS=str(args.rounds),
               AS_VERSION=args.version)
    check(not any(env.get(k) for k in ("BLOOD_RUBY_INFLECTOR_LIB", "RUBYOPT", "RUBYLIB")),
          "Use installed gems in a clean environment")
    files = {p.name: packaged_files(p) for p in (ROOT / "pkg/components").glob("blood-ruby-*.gem")}
    env["COMPONENT_FILES"] = json.dumps({name: list(entries) for name, entries in files.items()})
    saved = []
    if args.checkpoint:
        check(args.output.resolve() != args.checkpoint.resolve(), "Use a separate checkpoint file")
        config = checkpoint_config(args, files)
        if args.checkpoint.exists():
            state = json.loads(args.checkpoint.read_text())
            check(state["config"] == config, "Benchmark inputs changed. Start a fresh checkpoint")
            saved = state["samples"]
            check(len(saved) <= 2 * args.pairs, "Too many saved samples")
    resumed = len(saved)
    if args.limit is not None:
        check(args.checkpoint and args.limit > 0, "--limit needs a checkpoint and a positive process count")
    with tempfile.TemporaryDirectory() as directory:
        for index in range(args.pairs):
            env["ORDER_SEED"] = str(7157 + index)
            for mode in modes[::1 if index % 2 == 0 else -1]:
                path = Path(directory) / f"{mode}-{index}.json"
                if len(runs) < resumed:
                    sample = saved[len(runs)]
                else:
                    if args.limit and len(runs) - resumed >= args.limit:
                        print(f"Saved {len(runs)} of {2 * args.pairs} processes. Resume with the same checkpoint")
                        return
                    print(f"Pair {index + 1}/{args.pairs} · {mode}", flush=True)
                    subprocess.run(["taskset", "-c", args.cpus, args.ruby, "tools/benchmark-components.rb",
                                    str(args.redmine.resolve()), mode, str(path)], env=env, check=True, cwd=ROOT)
                    sample = json.loads(path.read_text())
                check(sample["mode"] == mode and sample["active_support"] == args.version, "Unexpected mode or Rails")
                expected = {name: files[name] for name in sample["gems"]}
                check(sample["installed"] == expected, "Installed component differs from the release package")
                if args.checkpoint and len(runs) >= resumed:
                    saved.append(sample)
                    save_checkpoint(args.checkpoint, config, saved)
                runs.append({key: value for key, value in sample.items() if key != "installed"})
    packages = next(x["gems"] for x in runs if x["mode"] != "stock")
    check(len(packages) == 2, "Expected both installed component gems")
    info = {
        "utc": datetime.now(timezone.utc).isoformat(timespec="seconds"), "cpus": args.cpus,
        "cpu": next(line.split(":", 1)[1].strip() for line in Path("/proc/cpuinfo").read_text().splitlines()
                    if line.startswith("model name")),
        "ruby": runs[0]["ruby"], "engine": runs[0]["engine"], "active_support": args.version,
        "pairs": args.pairs, "warmup": args.warmup, "calls": args.calls, "rounds": args.rounds, "modes": modes,
        "enabled": next(x["enabled"] for x in runs if x["mode"] != "stock"),
        "gems": {name: digest(ROOT / "pkg/components" / name) for name in packages},
        "samples": runs
    }
    info["summary"] = summarize(info)
    write(args.output, info)
    for name, row in info["summary"].items():
        print(f"{name:18s} {row['stock_ns']:8.1f} {row['adapter_ns']:8.1f}  {row['speedup']:5.2f}×")


def summarize(info):
    samples = info["samples"]
    pairs = info["pairs"]
    modes = info["modes"]
    check([r["mode"] for r in samples] == [m for i in range(pairs) for m in (modes if i % 2 == 0 else modes[::-1])],
          "Missing run or order changed")
    for sample in samples:
        for key in ("engine", "ruby", "active_support", "rounds", "calls", "warmup"):
            check(info[key] == sample[key], f"Different {key} across processes")
        stock = sample["mode"] == "stock"
        check(sample["enabled"] == ([] if stock else info["enabled"]), "Selection changed")
        check(sample["gems"] == ([] if stock else list(info["gems"])), "Unexpected components")
        check(set(sample["jobs"]) == set(METHODS), "Missing method")
    summary = {}
    for name in METHODS:
        first = samples[0]["jobs"][name]
        keys = ("inputs", "inputs_sha256", "outputs_sha256", "operations")
        row = {k: first[k] for k in keys}
        times = {m: [] for m in modes}
        alloc = {m: [] for m in modes}
        for sample in samples:
            job = sample["jobs"][name]
            check(all(first[k] == job[k] for k in keys), f"Inputs or outputs changed for {name}")
            n = job["operations"]
            check(n >= info["calls"] and first["inputs"] > 0 and len(job["ns"]) == info["rounds"] and
                  min(job["ns"]) > 0, f"Invalid sample for {name}")
            times[sample["mode"]].append(median(job["ns"]) / n)
            if info["engine"] == "ruby":
                check(len(job["allocations"]) == info["rounds"], "Missing allocations")
                alloc[sample["mode"]].append(median(job["allocations"]) / n)
        a, b = (times[m] for m in modes)
        row.update(stock_ns=median(a), adapter_ns=median(b), speedup=median(a) / median(b),
                   paired_speedups=[x / y for x, y in zip(a, b)],
                   enabled=any(m in info["enabled"] for m in COMPOSITES.get(name, (name,))))
        if info["engine"] == "ruby":
            row.update(stock_allocations=median(alloc[modes[0]]), adapter_allocations=median(alloc[modes[1]]))
        summary[name] = row
    return summary


def report(args):
    measurements = {}
    for file in args.inputs:
        data = json.loads(file.read_text())
        check(summarize(data) == data["summary"], "Invalid summary")
        for gem, value in data["gems"].items():
            check(value == digest(ROOT / "pkg/components" / gem), f"Rebuild or remeasure {gem}")
        key = data["engine"]
        check(key not in measurements, f"Duplicate {key} input")
        measurements[key] = data
    first = next(iter(measurements.values()))
    for data in measurements.values():
        for key in ("active_support", "pairs", "rounds", "calls", "cpu", "modes"):
            check(first[key] == data[key], f"Different {key} on {data['engine']}")
        for name in METHODS:
            for key in ("inputs_sha256", "outputs_sha256"):
                check(data["summary"][name][key] == first["summary"][name][key], f"Different {key} on {name}")
    write(ROOT / "results/components.json", measurements)
    lines = [f"# ActiveSupport {first['active_support']} component benchmarks", "",
             "These measurements isolate individual methods using Redmine 6.1.7 fixtures. "
             "See the [separate Redmine test](redmine.md) for full Rails requests.", "",
             "## Formatting one issue card", "",
             f"We used {first['summary']['issue_card']['inputs']} Redmine issue titles. Each time covers five string "
             "calls together. They make a URL slug, a three-word preview, a field label and a model title. "
             "These timings exclude HTML rendering and database queries.", "",
             "```ruby", "[title.parameterize, title.truncate_words(3), field.humanize, model.camelize.titleize]", "```", "",
             "| Engine | Rails (µs) | Rails + gem (µs) | Speedup | Pairs faster |",
             "| --- | ---: | ---: | ---: | ---: |"]
    for engine, data in measurements.items():
        card = data["summary"]["issue_card"]
        wins = sum(ratio > 1 for ratio in card["paired_speedups"])
        lines.append(f"| {LABELS[engine]} | {card['stock_ns']/1000:.2f} | {card['adapter_ns']/1000:.2f} | "
                     f"{card['speedup']:.2f}× | {wins} of {data['pairs']} |")
    lines += ["", "## Speedup by operation", "",
             "Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** "
             "An em dash means the default adapter leaves the method with Rails on that runtime.", "",
             "| Operation | " + " | ".join(LABELS[k] for k in measurements) + " |",
             "| --- |" + " ---: |" * len(measurements)]
    for name in (*METHODS[-1:], *METHODS[:-1]):
        values = [data["summary"][name] for data in measurements.values()]
        ratios = [f"{row['speedup']:.2f}×" if row["enabled"] else "—" for row in values]
        lines.append(f"| `{name}` | " + " | ".join(ratios) + " |")
    lines.extend(["", "Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. "
                  "They can benefit indirectly when the adapter accelerates methods they call.",
                  "", "## Inputs and timing", "",
                  "Model paths, class names, issue subjects, attribute names and multiline fixture records "
                  "come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. "
                  "We add multilingual place names and labels to 14 ASCII issue subjects. Decomposed cases use NFD, "
                  "and long cases join six consecutive decomposed subjects. Input preparation is outside the timer. "
                  "The I18n cases use Redmine's English issue updates and failed-save notices. The long case "
                  "repeats a joined pair with a percent escape four times and exercises repeated placeholders. "
                  "For nested keys, we build synthetic issue payloads from those inputs and verify the key types and "
                  "insertion order at every depth. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. "
                  "The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 "
                  "quotation marks with and without forced conversion. The repair ratios describe damaged input only. "
                  "Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds "
                  "`更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.", "",
                  f"Host CPU was {first['cpu']}. We ran {first['pairs']} pairs of fresh processes in alternating order "
                  f"with {first['rounds']} samples of at least {first['calls']:,} operations per method per process. "
                  "Each pair used the same shuffled order. We divide the medians of the per-process medians. "
                  "The input and result digests must match in every process across engines. Timings include garbage "
                  "collection and exclude loading, warmup and the output checks. JIT compilation and system load can "
                  "still affect the results. Compare stock and adapter columns within each engine.", "",
                  "The engine tables include **controls**. These use the Rails implementation in both processes, "
                  "with the other selected methods enabled in the adapter process. They show the variability of "
                  "short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.", ""])
    for key, data in measurements.items():
        lines += [f"## {LABELS[key]}", "", f"`{data['ruby']}`", "",
                  f"CPU affinity `{data['cpus']}` with at least {data['warmup']:,} warmup calls per workload.", "",
                  "| Operation | Stock ns | Adapter ns | Paired ratios |", "| --- | ---: | ---: | --- |"]
        for name in METHODS:
            row = data["summary"][name]
            ratios = ", ".join(f"{v:.2f}×" for v in row["paired_speedups"])
            label = f"`{name}`" if row["enabled"] else f"`{name}` (control)"
            lines.append(f"| {label} | {row['stock_ns']:,.1f} | {row['adapter_ns']:,.1f} | {ratios} |")
        lines.append("")
        if key == "ruby":
            lines += ["### CRuby allocations per operation", "",
                      "We divide the change in `GC.stat(:total_allocated_objects)` by the number of calls. "
                      "This includes the common benchmark loop. Ruby's counter excludes memory directly "
                      "allocated outside the Ruby heap.", "",
                      "| Operation | Stock | Adapter |", "| --- | ---: | ---: |"]
            for name in METHODS:
                row = data["summary"][name]
                if row["enabled"]:
                    lines.append(f"| `{name}` | {row['stock_allocations']:.2f} | {row['adapter_allocations']:.2f} |")
            lines.append("")
    lines += ["[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)"]
    (ROOT / "results/components.md").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True)
    runner = commands.add_parser("run")
    runner.add_argument("redmine", type=Path)
    runner.add_argument("output", type=Path)
    runner.add_argument("--ruby", default="ruby")
    runner.add_argument("--cpus", default=str(max(os.sched_getaffinity(0))))
    runner.add_argument("--version", default="8.1.4.1")
    runner.add_argument("--pairs", type=int, default=4)
    runner.add_argument("--warmup", type=int, default=16000)
    runner.add_argument("--calls", type=int, default=16000)
    runner.add_argument("--rounds", type=int, default=7)
    runner.add_argument("--all", action="store_true", help="explicitly select every adapter method")
    runner.add_argument("--checkpoint", type=Path, help="save and resume a validated prefix of complete processes")
    runner.add_argument("--limit", type=int, help="run at most this many new processes with --checkpoint")
    runner.set_defaults(func=run)
    combine = commands.add_parser("report")
    combine.add_argument("inputs", type=Path, nargs="+")
    combine.set_defaults(func=report)
    options = parser.parse_args()
    options.func(options)

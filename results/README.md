# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.6.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-26T10:21:06-07:00 HEAD 58a9899) [x86_64-linux]`

## Compatibility

The [RubySpec comparison](rubyspec.md) runs language, core, library and
command-line specs through upstream MSpec. It includes incomplete files,
example errors and matching passes on both engines.

The table below covers the smaller CRuby bootstrap selection on four engines.

| Suite (cases) | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| literal (153) | 153 | 153 | 149 | 150 |
| attr (3) | 3 | 3 | 3 | 3 |
| class (46) | 46 | 46 | 46 | 46 |
| method (247) | 247 | 247 | 232 | 247 |
| block (54) | 54 | 54 | 52 | 54 |
| proc (37) | 37 | 37 | 29 | 34 |
| flow (49) | 49 | 49 | 40 | 48 |
| exception (33) | 33 | 33 | 28 | 33 |
| jump (24) | 24 | 24 | 24 | 24 |
| massign (34) | 34 | 34 | 31 | 33 |
| **Total (680)** | **680** | **680** | **634** | **672** |
| Pass rate | 100.0% | 100.0% | 93.2% | 98.8% |

Each cell counts exact stdout and exit-status matches. [Individual failures](bootstrap.json)
are keyed by the source line of the corresponding assertion. The
[extractor](../tools/bootstrap_cases.rb) selects direct top-level `assert_equal` calls
with literal string values for both the expectation and the Ruby source from ten
[CRuby bootstrap files](https://github.com/ruby/ruby/tree/v4_1_0/bootstraptest).
The runner checks CRuby against the expected bytes and uses its exit status as
the reference, including programs that raise after registering an `at_exit` hook.
Each case runs in a fresh directory with a 3-second timeout.

This sample emphasizes method calls, control flow, and literal syntax.
It excludes dynamically generated assertions, other assertion types, most
standard library APIs, and the rest of the Ruby test suite. These cases guided
development of blood-ruby. The percentages describe only this selection.

## Single invocation

Median wall time in milliseconds per process over 15 samples, with
2 warm-up rounds. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 1.584 | 34.223 | 1.665 | 17.386 | 0.05× |
| [integers](../bench/integers.rb) | 41.191 | 54.074 | 29.813 | 27.268 | 0.76× |
| [fibonacci](../bench/fibonacci.rb) | 391.322 | 111.251 | 143.379 | 558.530 | 3.52× |
| [floats](../bench/floats.rb) | 60.826 | 55.333 | 28.823 | 90.516 | 1.10× |
| [sieve](../bench/sieve.rb) | 22.648 | 41.704 | 13.024 | 48.903 | 0.54× |
| [blocks](../bench/blocks.rb) | 29.592 | 49.981 | 53.956 | 72.746 | 0.59× |
| [objects](../bench/objects.rb) | 51.412 | 48.381 | 26.251 | 63.598 | 1.06× |
| [hashes](../bench/hashes.rb) | 56.640 | 54.489 | 36.102 | 65.968 | 1.04× |
| [words](../bench/words.rb) | 54.954 | 60.895 | 42.122 | 68.492 | 0.90× |
| [allocations](../bench/allocations.rb) | 27.578 | 49.453 | 20.536 | 74.056 | 0.56× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.162 | 3.399 | 0.186 | 1.787 | 0.05× |
| [integers](../bench/integers.rb) | 39.397 | 23.406 | 28.082 | 11.877 | 1.68× |
| [fibonacci](../bench/fibonacci.rb) | 386.747 | 80.720 | 141.778 | 525.213 | 4.79× |
| [floats](../bench/floats.rb) | 59.280 | 24.743 | 27.112 | 73.180 | 2.40× |
| [sieve](../bench/sieve.rb) | 21.109 | 11.248 | 11.383 | 32.011 | 1.88× |
| [blocks](../bench/blocks.rb) | 28.946 | 19.404 | 52.043 | 51.794 | 1.49× |
| [objects](../bench/objects.rb) | 50.049 | 17.309 | 24.388 | 47.812 | 2.89× |
| [hashes](../bench/hashes.rb) | 54.786 | 23.946 | 34.468 | 50.752 | 2.29× |
| [words](../bench/words.rb) | 53.142 | 28.612 | 39.842 | 50.154 | 1.86× |
| [allocations](../bench/allocations.rb) | 25.579 | 15.928 | 19.479 | 50.544 | 1.61× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 5.12 | 12.88 | 3.80 | 19.54 |
| integers | 5.05 | 12.71 | 3.68 | 19.65 |
| fibonacci | 5.01 | 12.84 | 3.73 | 19.84 |
| floats | 5.01 | 12.89 | 3.86 | 19.76 |
| sieve | 6.74 | 13.59 | 4.54 | 22.68 |
| blocks | 7.76 | 14.15 | 5.29 | 24.84 |
| objects | 5.24 | 12.83 | 3.87 | 19.90 |
| hashes | 5.57 | 12.75 | 3.72 | 19.89 |
| words | 5.81 | 16.12 | 3.72 | 25.32 |
| allocations | 5.70 | 15.07 | 3.74 | 28.68 |

## Measurement details

[The harness](../tools/benchmark.py) checks every exit status and all output
bytes against [fixed expected results](../bench/expected.json), including warm-ups
and memory runs. It launches the programs directly, with stdin closed, stdout and
stderr captured, no Ruby options from the environment, and no JIT enabled.
One untimed verification precedes the warm-ups. Every round shuffles the order
of all runtime and program pairs with a seeded generator.

Times span process launch through exit as observed by the parent, including
parsing, output and cleanup. Filesystem caches are warm. Measurements share a
host with other processes. The results describe these builds and inputs on one
machine. The [single-run samples](single.json) and [batched samples](batch.json)
contain wall times for whole processes, memory readings in KiB, seeds and SHA-256
digests of the scripts and executables.

# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.3.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-25T18:18:12-08:00 HEAD c3964b6) [x86_64-linux]`

## Compatibility

| Suite (cases) | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| literal (153) | 153 | 153 | 149 | 150 |
| attr (3) | 3 | 3 | 3 | 3 |
| class (46) | 46 | 46 | 46 | 46 |
| method (247) | 247 | 247 | 232 | 247 |
| block (54) | 54 | 54 | 52 | 54 |
| proc (37) | 37 | 37 | 29 | 34 |
| flow (49) | 49 | 49 | 40 | 48 |
| exception (33) | 32 | 33 | 28 | 33 |
| jump (24) | 24 | 24 | 24 | 24 |
| massign (34) | 33 | 34 | 31 | 33 |
| **Total (680)** | **678** | **680** | **634** | **672** |
| Pass rate | 99.7% | 100.0% | 93.2% | 98.8% |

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
| [startup](../bench/startup.rb) | 1.387 | 34.154 | 1.653 | 16.774 | 0.04× |
| [integers](../bench/integers.rb) | 43.540 | 54.055 | 29.677 | 27.311 | 0.81× |
| [fibonacci](../bench/fibonacci.rb) | 367.183 | 110.035 | 143.689 | 550.595 | 3.34× |
| [floats](../bench/floats.rb) | 55.550 | 55.095 | 28.908 | 87.790 | 1.01× |
| [sieve](../bench/sieve.rb) | 22.892 | 41.864 | 12.986 | 48.698 | 0.55× |
| [blocks](../bench/blocks.rb) | 27.793 | 49.945 | 53.864 | 72.481 | 0.56× |
| [objects](../bench/objects.rb) | 51.490 | 48.247 | 26.192 | 62.944 | 1.07× |
| [hashes](../bench/hashes.rb) | 51.090 | 54.662 | 35.914 | 66.605 | 0.93× |
| [words](../bench/words.rb) | 50.944 | 60.914 | 41.820 | 67.571 | 0.84× |
| [allocations](../bench/allocations.rb) | 26.726 | 49.109 | 20.380 | 73.328 | 0.54× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.140 | 3.391 | 0.189 | 1.683 | 0.04× |
| [integers](../bench/integers.rb) | 42.803 | 23.421 | 28.088 | 11.833 | 1.83× |
| [fibonacci](../bench/fibonacci.rb) | 366.069 | 81.169 | 141.705 | 521.017 | 4.51× |
| [floats](../bench/floats.rb) | 53.608 | 24.577 | 27.078 | 72.077 | 2.18× |
| [sieve](../bench/sieve.rb) | 21.548 | 11.191 | 11.381 | 32.052 | 1.93× |
| [blocks](../bench/blocks.rb) | 26.368 | 19.327 | 51.778 | 50.657 | 1.36× |
| [objects](../bench/objects.rb) | 50.374 | 17.481 | 24.394 | 47.778 | 2.88× |
| [hashes](../bench/hashes.rb) | 48.227 | 23.716 | 34.448 | 50.711 | 2.03× |
| [words](../bench/words.rb) | 49.487 | 28.816 | 39.967 | 49.868 | 1.72× |
| [allocations](../bench/allocations.rb) | 25.099 | 15.952 | 19.198 | 50.295 | 1.57× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 4.14 | 12.90 | 3.74 | 19.60 |
| integers | 4.02 | 12.85 | 3.87 | 19.76 |
| fibonacci | 4.34 | 12.84 | 3.80 | 19.66 |
| floats | 4.28 | 12.99 | 3.94 | 19.95 |
| sieve | 5.77 | 13.59 | 4.48 | 22.68 |
| blocks | 6.80 | 14.04 | 5.17 | 24.86 |
| objects | 4.21 | 12.81 | 3.72 | 19.84 |
| hashes | 4.55 | 12.96 | 3.80 | 19.89 |
| words | 5.05 | 16.09 | 3.74 | 25.32 |
| allocations | 4.73 | 15.07 | 3.74 | 28.81 |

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

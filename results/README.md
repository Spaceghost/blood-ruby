# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see the [Redmine and ActiveSupport report](redmine.md).

- **blood-ruby** · `blood-ruby 0.2.0 (Blood Ruby interpreter)`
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
| [startup](../bench/startup.rb) | 1.364 | 34.004 | 1.692 | 16.565 | 0.04× |
| [integers](../bench/integers.rb) | 43.348 | 54.121 | 29.695 | 27.157 | 0.80× |
| [fibonacci](../bench/fibonacci.rb) | 369.894 | 110.419 | 143.481 | 550.403 | 3.35× |
| [floats](../bench/floats.rb) | 55.620 | 55.638 | 28.873 | 87.569 | 1.00× |
| [sieve](../bench/sieve.rb) | 23.000 | 41.905 | 12.991 | 49.066 | 0.55× |
| [blocks](../bench/blocks.rb) | 28.201 | 50.316 | 53.776 | 72.362 | 0.56× |
| [objects](../bench/objects.rb) | 51.848 | 48.231 | 26.210 | 63.475 | 1.07× |
| [hashes](../bench/hashes.rb) | 50.392 | 54.833 | 36.056 | 66.487 | 0.92× |
| [words](../bench/words.rb) | 48.536 | 61.140 | 41.835 | 68.572 | 0.79× |
| [allocations](../bench/allocations.rb) | 26.663 | 49.613 | 20.535 | 74.559 | 0.54× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up rounds. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.149 | 3.620 | 0.204 | 1.839 | 0.04× |
| [integers](../bench/integers.rb) | 43.823 | 24.338 | 31.321 | 12.238 | 1.80× |
| [fibonacci](../bench/fibonacci.rb) | 386.160 | 82.786 | 151.679 | 568.347 | 4.66× |
| [floats](../bench/floats.rb) | 56.394 | 26.056 | 28.633 | 74.824 | 2.16× |
| [sieve](../bench/sieve.rb) | 21.861 | 11.383 | 12.906 | 34.574 | 1.92× |
| [blocks](../bench/blocks.rb) | 30.923 | 19.804 | 53.670 | 53.646 | 1.56× |
| [objects](../bench/objects.rb) | 52.578 | 18.485 | 25.643 | 55.569 | 2.84× |
| [hashes](../bench/hashes.rb) | 49.800 | 24.749 | 37.188 | 55.308 | 2.01× |
| [words](../bench/words.rb) | 50.810 | 30.474 | 40.887 | 53.693 | 1.67× |
| [allocations](../bench/allocations.rb) | 26.075 | 17.588 | 20.024 | 53.027 | 1.48× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 4.07 | 12.85 | 3.74 | 19.72 |
| integers | 4.14 | 12.83 | 3.80 | 19.83 |
| fibonacci | 4.27 | 12.96 | 3.72 | 19.90 |
| floats | 4.21 | 13.01 | 3.93 | 19.90 |
| sieve | 5.77 | 13.52 | 4.48 | 22.73 |
| blocks | 6.80 | 14.08 | 5.11 | 24.85 |
| objects | 4.21 | 12.92 | 3.61 | 19.90 |
| hashes | 4.61 | 12.82 | 3.91 | 19.89 |
| words | 5.04 | 16.23 | 3.83 | 25.38 |
| allocations | 4.79 | 15.03 | 3.86 | 28.68 |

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

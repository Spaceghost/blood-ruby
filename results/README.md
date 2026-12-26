# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see the [Redmine and ActiveSupport report](redmine.md).

- **blood-ruby** · `blood-ruby 0.1.0 (Blood Ruby interpreter)`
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
| [startup](../bench/startup.rb) | 1.422 | 34.525 | 1.717 | 17.751 | 0.04× |
| [integers](../bench/integers.rb) | 43.841 | 54.497 | 29.815 | 27.832 | 0.80× |
| [fibonacci](../bench/fibonacci.rb) | 369.761 | 111.332 | 147.034 | 562.415 | 3.32× |
| [floats](../bench/floats.rb) | 55.007 | 57.330 | 28.863 | 88.468 | 0.96× |
| [sieve](../bench/sieve.rb) | 22.941 | 42.397 | 13.128 | 49.453 | 0.54× |
| [blocks](../bench/blocks.rb) | 27.617 | 50.357 | 54.111 | 74.249 | 0.55× |
| [objects](../bench/objects.rb) | 51.169 | 48.854 | 26.273 | 63.937 | 1.05× |
| [hashes](../bench/hashes.rb) | 51.385 | 55.620 | 36.159 | 67.604 | 0.92× |
| [words](../bench/words.rb) | 49.665 | 61.958 | 42.347 | 69.854 | 0.80× |
| [allocations](../bench/allocations.rb) | 26.889 | 50.397 | 20.657 | 75.175 | 0.53× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up rounds. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.146 | 3.443 | 0.191 | 1.720 | 0.04× |
| [integers](../bench/integers.rb) | 42.248 | 23.447 | 28.516 | 11.855 | 1.80× |
| [fibonacci](../bench/fibonacci.rb) | 365.045 | 81.605 | 142.788 | 533.333 | 4.47× |
| [floats](../bench/floats.rb) | 53.749 | 24.819 | 27.160 | 72.637 | 2.17× |
| [sieve](../bench/sieve.rb) | 21.667 | 11.265 | 11.422 | 31.983 | 1.92× |
| [blocks](../bench/blocks.rb) | 26.231 | 19.460 | 51.930 | 50.976 | 1.35× |
| [objects](../bench/objects.rb) | 50.041 | 17.560 | 24.365 | 48.158 | 2.85× |
| [hashes](../bench/hashes.rb) | 48.602 | 23.849 | 34.455 | 50.663 | 2.04× |
| [words](../bench/words.rb) | 46.800 | 28.752 | 40.168 | 51.452 | 1.63× |
| [allocations](../bench/allocations.rb) | 25.300 | 16.009 | 19.206 | 50.270 | 1.58× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 4.08 | 12.82 | 3.80 | 19.58 |
| integers | 4.08 | 12.90 | 3.61 | 19.72 |
| fibonacci | 4.13 | 12.87 | 3.91 | 19.79 |
| floats | 4.08 | 12.92 | 3.80 | 19.89 |
| sieve | 5.77 | 13.59 | 4.55 | 22.81 |
| blocks | 6.73 | 14.07 | 5.10 | 24.79 |
| objects | 4.14 | 12.77 | 3.87 | 19.77 |
| hashes | 4.55 | 12.84 | 3.80 | 19.84 |
| words | 5.02 | 16.03 | 3.80 | 25.33 |
| allocations | 4.72 | 14.97 | 3.87 | 28.69 |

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

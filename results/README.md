# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).

- **blood-ruby** · `blood-ruby 0.1.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-22T23:28:22-08:00 HEAD f728c1b) [x86_64-linux]`

## Compatibility

| Suite (cases) | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| literal (153) | 153 | 153 | 149 | 150 |
| attr (3) | 3 | 3 | 3 | 3 |
| class (46) | 46 | 46 | 46 | 46 |
| method (247) | 247 | 247 | 232 | 247 |
| block (54) | 54 | 54 | 52 | 54 |
| proc (37) | 37 | 37 | 29 | 37 |
| flow (49) | 49 | 49 | 40 | 49 |
| exception (33) | 32 | 33 | 28 | 33 |
| jump (24) | 24 | 24 | 24 | 24 |
| massign (34) | 33 | 34 | 31 | 33 |
| **Total (680)** | **678** | **680** | **634** | **676** |
| Pass rate | 99.7% | 100.0% | 93.2% | 99.4% |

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
| [startup](../bench/startup.rb) | 1.098 | 34.080 | 1.667 | 15.839 | 0.03× |
| [integers](../bench/integers.rb) | 42.755 | 53.984 | 29.715 | 26.552 | 0.79× |
| [fibonacci](../bench/fibonacci.rb) | 338.832 | 110.240 | 143.251 | 547.865 | 3.07× |
| [floats](../bench/floats.rb) | 48.453 | 55.304 | 28.820 | 87.983 | 0.88× |
| [sieve](../bench/sieve.rb) | 21.777 | 41.757 | 13.005 | 48.109 | 0.52× |
| [blocks](../bench/blocks.rb) | 25.969 | 50.050 | 53.816 | 92.018 | 0.52× |
| [objects](../bench/objects.rb) | 41.468 | 48.150 | 26.212 | 61.647 | 0.86× |
| [hashes](../bench/hashes.rb) | 48.586 | 54.471 | 36.017 | 65.121 | 0.89× |
| [words](../bench/words.rb) | 44.331 | 61.279 | 41.732 | 68.135 | 0.72× |
| [allocations](../bench/allocations.rb) | 24.851 | 49.412 | 20.537 | 72.138 | 0.50× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up rounds. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.118 | 3.384 | 0.190 | 1.625 | 0.03× |
| [integers](../bench/integers.rb) | 41.832 | 23.390 | 28.059 | 12.298 | 1.79× |
| [fibonacci](../bench/fibonacci.rb) | 334.734 | 81.296 | 141.677 | 520.124 | 4.12× |
| [floats](../bench/floats.rb) | 47.417 | 24.695 | 27.064 | 73.930 | 1.92× |
| [sieve](../bench/sieve.rb) | 20.628 | 11.218 | 11.390 | 32.380 | 1.84× |
| [blocks](../bench/blocks.rb) | 24.738 | 19.241 | 51.635 | 76.249 | 1.29× |
| [objects](../bench/objects.rb) | 40.230 | 17.324 | 24.343 | 47.150 | 2.32× |
| [hashes](../bench/hashes.rb) | 47.119 | 23.705 | 34.394 | 50.518 | 1.99× |
| [words](../bench/words.rb) | 42.733 | 28.586 | 39.953 | 51.612 | 1.49× |
| [allocations](../bench/allocations.rb) | 23.383 | 15.905 | 19.153 | 49.774 | 1.47× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 3.03 | 12.88 | 3.80 | 17.99 |
| integers | 3.09 | 12.77 | 3.72 | 18.25 |
| fibonacci | 3.09 | 12.71 | 3.72 | 18.19 |
| floats | 3.11 | 12.92 | 3.93 | 18.37 |
| sieve | 4.61 | 13.51 | 4.47 | 21.21 |
| blocks | 5.71 | 14.07 | 5.11 | 21.25 |
| objects | 3.16 | 12.81 | 3.74 | 18.49 |
| hashes | 3.34 | 12.79 | 3.91 | 18.25 |
| words | 3.66 | 16.17 | 3.73 | 23.79 |
| allocations | 3.61 | 14.92 | 3.72 | 26.98 |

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

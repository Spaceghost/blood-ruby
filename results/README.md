# Local Ruby comparison

Measured on 2026-12-27 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.11.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-26T18:51:48-08:00 HEAD cd02b5b) [x86_64-linux]`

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
| [startup](../bench/startup.rb) | 1.913 | 34.381 | 1.687 | 17.180 | 0.06× |
| [integers](../bench/integers.rb) | 45.676 | 54.147 | 29.707 | 25.882 | 0.84× |
| [fibonacci](../bench/fibonacci.rb) | 420.175 | 111.540 | 143.727 | 559.690 | 3.77× |
| [floats](../bench/floats.rb) | 64.265 | 55.680 | 28.831 | 91.118 | 1.15× |
| [sieve](../bench/sieve.rb) | 24.638 | 42.400 | 13.057 | 50.423 | 0.58× |
| [blocks](../bench/blocks.rb) | 29.027 | 50.278 | 53.784 | 68.713 | 0.58× |
| [objects](../bench/objects.rb) | 53.202 | 48.395 | 26.223 | 59.616 | 1.10× |
| [hashes](../bench/hashes.rb) | 64.392 | 54.560 | 36.087 | 66.397 | 1.18× |
| [words](../bench/words.rb) | 69.405 | 61.259 | 41.882 | 68.961 | 1.13× |
| [allocations](../bench/allocations.rb) | 29.254 | 49.292 | 20.509 | 76.436 | 0.59× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.215 | 3.469 | 0.184 | 1.765 | 0.06× |
| [integers](../bench/integers.rb) | 43.855 | 23.529 | 28.123 | 10.355 | 1.86× |
| [fibonacci](../bench/fibonacci.rb) | 412.135 | 82.412 | 144.849 | 536.689 | 5.00× |
| [floats](../bench/floats.rb) | 62.150 | 24.680 | 27.133 | 74.491 | 2.52× |
| [sieve](../bench/sieve.rb) | 22.793 | 11.247 | 11.418 | 33.232 | 2.03× |
| [blocks](../bench/blocks.rb) | 27.385 | 19.259 | 52.572 | 51.461 | 1.42× |
| [objects](../bench/objects.rb) | 51.050 | 17.311 | 24.363 | 43.924 | 2.95× |
| [hashes](../bench/hashes.rb) | 62.664 | 23.917 | 34.677 | 50.615 | 2.62× |
| [words](../bench/words.rb) | 67.708 | 28.563 | 40.038 | 51.370 | 2.37× |
| [allocations](../bench/allocations.rb) | 27.725 | 15.976 | 19.514 | 51.795 | 1.74× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 6.18 | 12.90 | 3.92 | 19.55 |
| integers | 6.23 | 12.78 | 3.92 | 19.80 |
| fibonacci | 6.35 | 12.80 | 3.80 | 19.79 |
| floats | 6.43 | 13.07 | 3.86 | 19.79 |
| sieve | 7.86 | 13.52 | 4.67 | 22.69 |
| blocks | 8.86 | 13.90 | 5.05 | 22.93 |
| objects | 6.42 | 12.83 | 3.80 | 19.98 |
| hashes | 6.68 | 12.83 | 3.67 | 19.92 |
| words | 6.87 | 16.13 | 3.72 | 25.95 |
| allocations | 6.98 | 15.09 | 3.80 | 29.73 |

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

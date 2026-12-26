# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.4.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-25T18:18:12-08:00 HEAD c3964b6) [x86_64-linux]`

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
| [startup](../bench/startup.rb) | 1.484 | 34.261 | 1.667 | 17.039 | 0.04× |
| [integers](../bench/integers.rb) | 39.463 | 54.039 | 29.863 | 27.309 | 0.73× |
| [fibonacci](../bench/fibonacci.rb) | 366.506 | 109.921 | 143.072 | 552.294 | 3.33× |
| [floats](../bench/floats.rb) | 56.750 | 55.220 | 28.839 | 87.889 | 1.03× |
| [sieve](../bench/sieve.rb) | 21.090 | 42.013 | 13.006 | 48.801 | 0.50× |
| [blocks](../bench/blocks.rb) | 29.391 | 50.284 | 53.816 | 72.499 | 0.58× |
| [objects](../bench/objects.rb) | 50.387 | 48.153 | 26.189 | 63.875 | 1.05× |
| [hashes](../bench/hashes.rb) | 53.391 | 54.461 | 35.889 | 66.751 | 0.98× |
| [words](../bench/words.rb) | 52.164 | 61.225 | 41.806 | 68.128 | 0.85× |
| [allocations](../bench/allocations.rb) | 25.696 | 49.760 | 20.466 | 74.090 | 0.52× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.148 | 3.443 | 0.187 | 1.732 | 0.04× |
| [integers](../bench/integers.rb) | 38.214 | 23.437 | 28.184 | 11.863 | 1.63× |
| [fibonacci](../bench/fibonacci.rb) | 380.887 | 80.774 | 141.559 | 523.740 | 4.72× |
| [floats](../bench/floats.rb) | 55.758 | 24.656 | 27.093 | 72.016 | 2.26× |
| [sieve](../bench/sieve.rb) | 19.697 | 11.246 | 11.378 | 32.100 | 1.75× |
| [blocks](../bench/blocks.rb) | 26.683 | 19.314 | 51.918 | 51.071 | 1.38× |
| [objects](../bench/objects.rb) | 49.213 | 17.367 | 24.344 | 48.109 | 2.83× |
| [hashes](../bench/hashes.rb) | 51.336 | 23.968 | 34.267 | 50.530 | 2.14× |
| [words](../bench/words.rb) | 50.602 | 28.700 | 40.132 | 50.460 | 1.76× |
| [allocations](../bench/allocations.rb) | 23.913 | 16.035 | 19.216 | 50.749 | 1.49× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 4.43 | 12.94 | 3.73 | 19.59 |
| integers | 4.38 | 12.82 | 3.87 | 19.77 |
| fibonacci | 4.49 | 12.92 | 3.80 | 19.71 |
| floats | 4.43 | 13.12 | 3.86 | 19.71 |
| sieve | 5.94 | 13.71 | 4.49 | 22.55 |
| blocks | 7.13 | 13.97 | 5.24 | 24.96 |
| objects | 4.63 | 12.88 | 3.87 | 19.90 |
| hashes | 4.75 | 12.72 | 3.92 | 19.90 |
| words | 5.00 | 16.12 | 3.87 | 25.38 |
| allocations | 5.07 | 14.96 | 3.87 | 28.63 |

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

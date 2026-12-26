# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.5.0 (Blood Ruby interpreter)`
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
| [startup](../bench/startup.rb) | 1.536 | 34.715 | 1.714 | 17.478 | 0.04× |
| [integers](../bench/integers.rb) | 42.870 | 54.555 | 29.842 | 27.605 | 0.79× |
| [fibonacci](../bench/fibonacci.rb) | 389.303 | 112.272 | 143.841 | 561.786 | 3.47× |
| [floats](../bench/floats.rb) | 60.633 | 56.108 | 28.982 | 88.713 | 1.08× |
| [sieve](../bench/sieve.rb) | 25.281 | 42.419 | 13.072 | 49.323 | 0.60× |
| [blocks](../bench/blocks.rb) | 28.183 | 50.482 | 54.258 | 74.246 | 0.56× |
| [objects](../bench/objects.rb) | 51.878 | 48.627 | 26.310 | 65.235 | 1.07× |
| [hashes](../bench/hashes.rb) | 58.672 | 55.530 | 36.242 | 66.697 | 1.06× |
| [words](../bench/words.rb) | 60.293 | 62.044 | 41.984 | 68.724 | 0.97× |
| [allocations](../bench/allocations.rb) | 27.475 | 50.123 | 20.645 | 74.356 | 0.55× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.161 | 3.431 | 0.197 | 1.858 | 0.05× |
| [integers](../bench/integers.rb) | 39.833 | 23.762 | 28.527 | 12.055 | 1.68× |
| [fibonacci](../bench/fibonacci.rb) | 387.898 | 81.446 | 144.783 | 534.473 | 4.76× |
| [floats](../bench/floats.rb) | 60.172 | 25.083 | 27.141 | 72.474 | 2.40× |
| [sieve](../bench/sieve.rb) | 24.760 | 11.290 | 11.404 | 33.097 | 2.19× |
| [blocks](../bench/blocks.rb) | 27.015 | 19.481 | 52.452 | 51.160 | 1.39× |
| [objects](../bench/objects.rb) | 49.755 | 17.425 | 25.083 | 47.907 | 2.86× |
| [hashes](../bench/hashes.rb) | 55.800 | 23.986 | 35.273 | 53.265 | 2.33× |
| [words](../bench/words.rb) | 60.833 | 28.776 | 41.124 | 51.545 | 2.11× |
| [allocations](../bench/allocations.rb) | 26.099 | 16.200 | 19.292 | 51.170 | 1.61× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 4.74 | 13.00 | 3.78 | 19.54 |
| integers | 4.80 | 12.77 | 3.72 | 19.77 |
| fibonacci | 4.75 | 12.84 | 3.72 | 19.84 |
| floats | 4.79 | 12.95 | 3.93 | 19.71 |
| sieve | 6.30 | 13.58 | 4.47 | 22.54 |
| blocks | 7.40 | 14.02 | 5.29 | 24.88 |
| objects | 4.85 | 12.79 | 3.73 | 19.89 |
| hashes | 5.35 | 12.94 | 3.91 | 20.02 |
| words | 5.48 | 16.07 | 3.92 | 25.38 |
| allocations | 5.49 | 15.09 | 3.72 | 28.81 |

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

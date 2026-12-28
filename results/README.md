# Local Ruby comparison

Measured on 2026-12-28 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.13.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-27T15:41:50-08:00 HEAD a1186b6) [x86_64-linux]`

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

## Blood Ruby 0.12.0 to 0.13.0

Both binaries ran the same scripts back to back, reversing order each round.
Negative percentages mean less elapsed time or memory. Each change uses the
ratio of the two medians. Small changes can come from noise on the shared host.

| Program | Single ms 0.12.0 → 0.13.0 | Change | Repeated ms 0.12.0 → 0.13.0 | Change | Peak MiB 0.12.0 → 0.13.0 | Change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 2.056 → 2.172 | +5.6% | 0.219 → 0.223 | +1.6% | 6.621 → 6.918 | +4.5% |
| integers | 35.865 → 30.438 | -15.1% | 33.815 → 29.658 | -12.3% | 6.617 → 6.910 | +4.4% |
| fibonacci | 238.571 → 232.806 | -2.4% | 225.795 → 227.992 | +1.0% | 6.613 → 6.902 | +4.4% |
| floats | 19.338 → 16.386 | -15.3% | 16.986 → 14.211 | -16.3% | 6.746 → 6.855 | +1.6% |
| sieve | 23.470 → 23.219 | -1.1% | 20.365 → 20.490 | +0.6% | 8.246 → 8.418 | +2.1% |
| blocks | 27.399 → 12.779 | -53.4% | 25.232 → 10.634 | -57.9% | 9.250 → 9.660 | +4.4% |
| objects | 47.009 → 32.882 | -30.1% | 45.490 → 29.573 | -35.0% | 6.754 → 7.168 | +6.1% |
| hashes | 54.617 → 51.705 | -5.3% | 51.873 → 48.909 | -5.7% | 7.121 → 7.043 | -1.1% |
| words | 59.294 → 58.702 | -1.0% | 55.198 → 54.764 | -0.8% | 7.129 → 7.414 | +4.0% |
| allocations | 31.564 → 30.618 | -3.0% | 28.883 → 27.689 | -4.1% | 7.125 → 7.527 | +5.6% |

Previous binary SHA-256 `493efde031186551f8e00671469a472ee26dc01b48bef454390d394116e6ce2f`.

The raw files include child CPU milliseconds (user plus system time).
Comparing those with wall time helps spot scheduling delays.

## Single invocation

Median wall time in milliseconds per process over 15 samples, with
2 warm-up rounds. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 2.172 | 43.822 | 1.931 | 21.449 | 0.05× |
| [integers](../bench/integers.rb) | 30.438 | 63.707 | 30.413 | 27.975 | 0.48× |
| [fibonacci](../bench/fibonacci.rb) | 232.806 | 119.343 | 146.205 | 597.887 | 1.95× |
| [floats](../bench/floats.rb) | 16.386 | 57.795 | 30.674 | 95.758 | 0.28× |
| [sieve](../bench/sieve.rb) | 23.219 | 43.959 | 13.364 | 55.864 | 0.53× |
| [blocks](../bench/blocks.rb) | 12.779 | 52.144 | 57.507 | 82.373 | 0.25× |
| [objects](../bench/objects.rb) | 32.882 | 50.884 | 27.664 | 61.129 | 0.65× |
| [hashes](../bench/hashes.rb) | 51.705 | 58.502 | 37.374 | 68.802 | 0.88× |
| [words](../bench/words.rb) | 58.702 | 63.461 | 43.469 | 75.991 | 0.93× |
| [allocations](../bench/allocations.rb) | 30.618 | 52.822 | 21.677 | 77.018 | 0.58× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.223 | 3.432 | 0.199 | 1.728 | 0.06× |
| [integers](../bench/integers.rb) | 29.658 | 23.420 | 28.060 | 11.072 | 1.27× |
| [fibonacci](../bench/fibonacci.rb) | 227.992 | 79.617 | 143.524 | 522.170 | 2.86× |
| [floats](../bench/floats.rb) | 14.211 | 24.602 | 27.137 | 77.207 | 0.58× |
| [sieve](../bench/sieve.rb) | 20.490 | 11.248 | 11.435 | 33.140 | 1.82× |
| [blocks](../bench/blocks.rb) | 10.634 | 19.375 | 54.649 | 53.491 | 0.55× |
| [objects](../bench/objects.rb) | 29.573 | 17.376 | 24.374 | 42.882 | 1.70× |
| [hashes](../bench/hashes.rb) | 48.909 | 23.877 | 34.578 | 51.150 | 2.05× |
| [words](../bench/words.rb) | 54.764 | 28.603 | 40.129 | 51.057 | 1.91× |
| [allocations](../bench/allocations.rb) | 27.689 | 16.252 | 19.255 | 50.361 | 1.70× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 6.92 | 12.87 | 3.79 | 19.60 |
| integers | 6.91 | 12.72 | 3.73 | 19.67 |
| fibonacci | 6.90 | 12.71 | 3.73 | 19.73 |
| floats | 6.86 | 12.83 | 3.86 | 19.55 |
| sieve | 8.42 | 13.46 | 4.49 | 22.70 |
| blocks | 9.66 | 14.05 | 5.16 | 25.43 |
| objects | 7.17 | 12.63 | 3.68 | 19.68 |
| hashes | 7.04 | 12.83 | 3.73 | 19.82 |
| words | 7.41 | 16.09 | 3.64 | 25.74 |
| allocations | 7.53 | 14.84 | 3.73 | 29.71 |

## CPU time

Median user plus system milliseconds per program, excluding time
waiting to be scheduled. Repeated runs divide by the repetition count.
The last two columns compare Blood Ruby to its previous release.
Positive changes mean more CPU time.

| Single invocation | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 1.705 | 35.167 | 1.443 | 17.329 | 1.666 | +2.3% |
| integers | 29.719 | 55.021 | 29.379 | 26.713 | 35.105 | -15.3% |
| fibonacci | 221.404 | 111.106 | 143.003 | 547.548 | 227.411 | -2.6% |
| floats | 15.765 | 55.943 | 28.513 | 91.758 | 18.469 | -14.6% |
| sieve | 22.090 | 42.036 | 12.643 | 50.165 | 21.919 | +0.8% |
| blocks | 12.096 | 50.616 | 53.914 | 74.611 | 26.634 | -54.6% |
| objects | 29.790 | 48.657 | 25.866 | 58.991 | 43.655 | -31.8% |
| hashes | 50.357 | 55.159 | 35.785 | 66.442 | 52.384 | -3.9% |
| words | 56.779 | 61.351 | 42.134 | 69.136 | 57.166 | -0.7% |
| allocations | 29.834 | 50.773 | 20.219 | 75.246 | 30.980 | -3.7% |

| Repeated work | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 0.178 | 3.342 | 0.152 | 1.676 | 0.172 | +3.3% |
| integers | 28.387 | 23.287 | 27.902 | 10.902 | 33.482 | -15.2% |
| fibonacci | 221.219 | 79.273 | 141.020 | 516.135 | 224.044 | -1.3% |
| floats | 14.091 | 24.444 | 26.902 | 76.017 | 16.859 | -16.4% |
| sieve | 20.327 | 11.128 | 11.286 | 32.805 | 20.231 | +0.5% |
| blocks | 10.412 | 19.232 | 51.905 | 52.914 | 24.885 | -58.2% |
| objects | 27.981 | 17.239 | 24.212 | 42.550 | 42.022 | -33.4% |
| hashes | 48.341 | 23.750 | 34.188 | 50.567 | 49.771 | -2.9% |
| words | 54.227 | 28.442 | 39.834 | 50.403 | 54.625 | -0.7% |
| allocations | 27.496 | 16.031 | 19.092 | 50.052 | 28.676 | -4.1% |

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
contain wall and CPU times for whole processes, memory readings in KiB, seeds and SHA-256
digests of the scripts and executables.

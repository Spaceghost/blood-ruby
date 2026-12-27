# Local Ruby comparison

Measured on 2026-12-27 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.12.0 (Blood Ruby interpreter)`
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

## Blood Ruby 0.11.0 to 0.12.0

Both binaries ran the same scripts back to back, reversing order each round.
Negative percentages mean less elapsed time or memory. Each change uses the
ratio of the two medians. Small changes can come from noise on the shared host.

| Program | Single ms 0.11.0 → 0.12.0 | Change | Repeated ms 0.11.0 → 0.12.0 | Change | Peak MiB 0.11.0 → 0.12.0 | Change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 2.236 → 2.206 | -1.3% | 0.224 → 0.224 | 0.0% | 6.230 → 6.609 | +6.1% |
| integers | 75.380 → 47.942 | -36.4% | 41.749 → 36.373 | -12.9% | 6.184 → 6.621 | +7.1% |
| fibonacci | 599.288 → 293.755 | -51.0% | 451.719 → 252.298 | -44.1% | 6.184 → 6.621 | +7.1% |
| floats | 76.877 → 21.720 | -71.7% | 69.656 → 17.603 | -74.7% | 6.355 → 6.625 | +4.2% |
| sieve | 30.953 → 24.496 | -20.9% | 22.977 → 20.897 | -9.1% | 7.809 → 8.246 | +5.6% |
| blocks | 34.772 → 34.694 | -0.2% | 30.665 → 30.104 | -1.8% | 8.809 → 9.246 | +5.0% |
| objects | 67.723 → 50.325 | -25.7% | 55.062 → 47.186 | -14.3% | 6.496 → 6.754 | +4.0% |
| hashes | 88.494 → 66.246 | -25.1% | 64.772 → 53.180 | -17.9% | 6.617 → 7.066 | +6.8% |
| words | 80.553 → 76.998 | -4.4% | 81.212 → 64.583 | -20.5% | 6.746 → 7.129 | +5.7% |
| allocations | 39.515 → 34.539 | -12.6% | 29.505 → 29.574 | +0.2% | 6.859 → 7.121 | +3.8% |

Previous binary SHA-256 `395acc45a707ddb1cd174b347a815d8a1f4777ca157c7a5e9050ae9637825835`.

The raw files include child CPU milliseconds (user plus system time).
Comparing those with wall time helps spot scheduling delays.

## Single invocation

Median wall time in milliseconds per process over 15 samples, with
2 warm-up rounds. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 2.206 | 46.004 | 2.298 | 19.448 | 0.05× |
| [integers](../bench/integers.rb) | 47.942 | 69.515 | 32.428 | 34.481 | 0.69× |
| [fibonacci](../bench/fibonacci.rb) | 293.755 | 150.593 | 224.894 | 811.397 | 1.95× |
| [floats](../bench/floats.rb) | 21.720 | 69.898 | 29.867 | 123.007 | 0.31× |
| [sieve](../bench/sieve.rb) | 24.496 | 48.372 | 20.082 | 60.321 | 0.51× |
| [blocks](../bench/blocks.rb) | 34.694 | 68.789 | 80.422 | 75.652 | 0.50× |
| [objects](../bench/objects.rb) | 50.325 | 52.529 | 31.891 | 78.944 | 0.96× |
| [hashes](../bench/hashes.rb) | 66.246 | 66.736 | 47.354 | 74.109 | 0.99× |
| [words](../bench/words.rb) | 76.998 | 76.525 | 48.114 | 115.978 | 1.01× |
| [allocations](../bench/allocations.rb) | 34.539 | 55.648 | 26.160 | 93.038 | 0.62× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.224 | 4.633 | 0.195 | 1.796 | 0.05× |
| [integers](../bench/integers.rb) | 36.373 | 23.997 | 33.437 | 12.975 | 1.52× |
| [fibonacci](../bench/fibonacci.rb) | 252.298 | 94.390 | 189.842 | 665.497 | 2.67× |
| [floats](../bench/floats.rb) | 17.603 | 24.939 | 32.839 | 78.352 | 0.71× |
| [sieve](../bench/sieve.rb) | 20.897 | 11.515 | 12.807 | 37.807 | 1.81× |
| [blocks](../bench/blocks.rb) | 30.104 | 20.193 | 62.456 | 57.280 | 1.49× |
| [objects](../bench/objects.rb) | 47.186 | 19.357 | 24.779 | 45.955 | 2.44× |
| [hashes](../bench/hashes.rb) | 53.180 | 28.299 | 43.280 | 53.266 | 1.88× |
| [words](../bench/words.rb) | 64.583 | 30.693 | 45.853 | 52.511 | 2.10× |
| [allocations](../bench/allocations.rb) | 29.574 | 26.250 | 22.913 | 55.369 | 1.13× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 6.61 | 12.78 | 3.74 | 19.67 |
| integers | 6.62 | 12.72 | 3.80 | 19.79 |
| fibonacci | 6.62 | 12.88 | 3.72 | 19.80 |
| floats | 6.62 | 12.89 | 4.04 | 19.79 |
| sieve | 8.25 | 13.75 | 4.54 | 22.83 |
| blocks | 9.25 | 14.12 | 5.29 | 22.93 |
| objects | 6.75 | 12.84 | 3.92 | 19.92 |
| hashes | 7.07 | 12.92 | 3.80 | 19.93 |
| words | 7.13 | 16.09 | 3.68 | 25.95 |
| allocations | 7.12 | 14.95 | 3.80 | 29.72 |

## CPU time

Median user plus system milliseconds per program, excluding time
waiting to be scheduled. Repeated runs divide by the repetition count.
The last two columns compare Blood Ruby to its previous release.
Positive changes mean more CPU time.

| Single invocation | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 1.648 | 35.927 | 1.454 | 17.560 | 1.552 | +6.2% |
| integers | 35.285 | 55.353 | 29.417 | 26.891 | 44.110 | -20.0% |
| fibonacci | 227.814 | 112.413 | 143.757 | 561.517 | 422.990 | -46.1% |
| floats | 18.555 | 56.559 | 28.407 | 91.316 | 63.657 | -70.9% |
| sieve | 21.892 | 43.005 | 12.738 | 51.273 | 23.907 | -8.4% |
| blocks | 26.662 | 51.370 | 54.113 | 69.543 | 28.641 | -6.9% |
| objects | 43.671 | 49.256 | 25.980 | 60.471 | 52.861 | -17.4% |
| hashes | 52.363 | 55.306 | 35.884 | 67.260 | 64.603 | -18.9% |
| words | 57.562 | 62.111 | 42.685 | 70.549 | 70.560 | -18.4% |
| allocations | 31.128 | 50.361 | 20.619 | 77.760 | 29.528 | +5.4% |

| Repeated work | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 0.174 | 3.568 | 0.149 | 1.728 | 0.169 | +2.9% |
| integers | 33.607 | 23.316 | 28.034 | 10.294 | 41.071 | -18.2% |
| fibonacci | 225.137 | 79.861 | 141.802 | 530.191 | 408.057 | -44.8% |
| floats | 16.866 | 24.686 | 27.196 | 74.430 | 61.827 | -72.7% |
| sieve | 20.285 | 11.240 | 11.360 | 32.857 | 22.025 | -7.9% |
| blocks | 25.075 | 19.533 | 52.158 | 51.707 | 27.498 | -8.8% |
| objects | 41.988 | 17.346 | 24.280 | 44.024 | 50.444 | -16.8% |
| hashes | 50.011 | 24.035 | 34.590 | 50.586 | 62.054 | -19.4% |
| words | 55.487 | 28.807 | 40.528 | 51.045 | 68.075 | -18.5% |
| allocations | 28.840 | 16.352 | 19.335 | 52.389 | 27.202 | +6.0% |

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

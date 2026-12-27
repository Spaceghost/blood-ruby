# Local Ruby comparison

Measured on 2026-12-27 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.13.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-27T08:06:57-08:00 HEAD 0628073) [x86_64-linux]`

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
Each case runs in a fresh directory with a 15-second timeout.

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
| startup | 2.371 → 2.489 | +5.0% | 0.234 → 0.242 | +3.5% | 6.629 → 6.719 | +1.4% |
| integers | 39.781 → 35.758 | -10.1% | 42.407 → 31.692 | -25.3% | 6.500 → 6.840 | +5.2% |
| fibonacci | 343.981 → 304.467 | -11.5% | 262.046 → 285.958 | +9.1% | 6.566 → 6.965 | +6.1% |
| floats | 22.573 → 17.321 | -23.3% | 21.476 → 17.740 | -17.4% | 6.691 → 6.910 | +3.3% |
| sieve | 27.372 → 27.819 | +1.6% | 21.730 → 27.101 | +24.7% | 8.238 → 8.453 | +2.6% |
| blocks | 29.775 → 14.325 | -51.9% | 28.373 → 12.622 | -55.5% | 9.125 → 9.707 | +6.4% |
| objects | 57.518 → 44.809 | -22.1% | 51.294 → 31.281 | -39.0% | 6.738 → 6.965 | +3.4% |
| hashes | 61.587 → 62.985 | +2.3% | 54.888 → 60.193 | +9.7% | 7.129 → 6.844 | -4.0% |
| words | 73.640 → 72.717 | -1.3% | 66.645 → 64.623 | -3.0% | 7.129 → 7.723 | +8.3% |
| allocations | 35.804 → 41.895 | +17.0% | 38.992 → 30.371 | -22.1% | 7.254 → 7.586 | +4.6% |

Previous binary SHA-256 `493efde031186551f8e00671469a472ee26dc01b48bef454390d394116e6ce2f`.

The raw files include child CPU milliseconds (user plus system time).
Comparing those with wall time helps spot scheduling delays.

## Single invocation

Median wall time in milliseconds per process over 15 samples, with
2 warm-up rounds. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 2.489 | 42.186 | 2.991 | 19.617 | 0.06× |
| [integers](../bench/integers.rb) | 35.758 | 68.487 | 43.041 | 31.935 | 0.52× |
| [fibonacci](../bench/fibonacci.rb) | 304.467 | 154.016 | 174.503 | 773.618 | 1.98× |
| [floats](../bench/floats.rb) | 17.321 | 77.055 | 37.160 | 115.514 | 0.22× |
| [sieve](../bench/sieve.rb) | 27.819 | 72.126 | 15.604 | 70.607 | 0.39× |
| [blocks](../bench/blocks.rb) | 14.325 | 69.317 | 66.439 | 80.914 | 0.21× |
| [objects](../bench/objects.rb) | 44.809 | 66.419 | 34.439 | 97.181 | 0.67× |
| [hashes](../bench/hashes.rb) | 62.985 | 65.748 | 43.938 | 92.255 | 0.96× |
| [words](../bench/words.rb) | 72.717 | 78.089 | 51.719 | 80.089 | 0.93× |
| [allocations](../bench/allocations.rb) | 41.895 | 60.787 | 25.414 | 106.044 | 0.69× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.242 | 4.210 | 0.206 | 2.521 | 0.06× |
| [integers](../bench/integers.rb) | 31.692 | 26.962 | 33.457 | 11.734 | 1.18× |
| [fibonacci](../bench/fibonacci.rb) | 285.958 | 92.071 | 192.916 | 626.880 | 3.11× |
| [floats](../bench/floats.rb) | 17.740 | 30.357 | 37.225 | 90.221 | 0.58× |
| [sieve](../bench/sieve.rb) | 27.101 | 13.010 | 12.807 | 38.133 | 2.08× |
| [blocks](../bench/blocks.rb) | 12.622 | 21.278 | 55.570 | 76.939 | 0.59× |
| [objects](../bench/objects.rb) | 31.281 | 18.421 | 28.537 | 63.136 | 1.70× |
| [hashes](../bench/hashes.rb) | 60.193 | 33.205 | 42.542 | 60.229 | 1.81× |
| [words](../bench/words.rb) | 64.623 | 36.803 | 44.494 | 63.849 | 1.76× |
| [allocations](../bench/allocations.rb) | 30.371 | 20.088 | 34.406 | 63.542 | 1.51× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 6.72 | 12.87 | 3.80 | 19.39 |
| integers | 6.84 | 12.88 | 3.87 | 19.52 |
| fibonacci | 6.96 | 12.77 | 3.80 | 19.45 |
| floats | 6.91 | 12.84 | 3.86 | 19.52 |
| sieve | 8.45 | 13.51 | 4.47 | 22.60 |
| blocks | 9.71 | 14.20 | 5.05 | 22.65 |
| objects | 6.96 | 12.79 | 3.61 | 19.64 |
| hashes | 6.84 | 12.78 | 3.91 | 19.64 |
| words | 7.72 | 16.06 | 3.72 | 25.81 |
| allocations | 7.59 | 14.96 | 3.92 | 29.31 |

## CPU time

Median user plus system milliseconds per program, excluding time
waiting to be scheduled. Repeated runs divide by the repetition count.
The last two columns compare Blood Ruby to its previous release.
Positive changes mean more CPU time.

| Single invocation | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 1.748 | 35.808 | 1.448 | 17.698 | 1.663 | +5.1% |
| integers | 30.500 | 55.995 | 29.484 | 26.529 | 35.317 | -13.6% |
| fibonacci | 226.657 | 112.902 | 144.032 | 561.820 | 227.728 | -0.5% |
| floats | 15.555 | 57.470 | 28.778 | 91.558 | 18.645 | -16.6% |
| sieve | 22.095 | 44.005 | 12.757 | 51.614 | 22.076 | +0.1% |
| blocks | 12.237 | 51.830 | 54.505 | 70.102 | 26.622 | -54.0% |
| objects | 30.165 | 50.365 | 26.108 | 61.005 | 43.798 | -31.1% |
| hashes | 51.149 | 56.627 | 36.132 | 67.477 | 52.774 | -3.1% |
| words | 58.106 | 63.568 | 42.859 | 70.269 | 58.330 | -0.4% |
| allocations | 31.188 | 51.473 | 20.706 | 78.133 | 31.269 | -0.3% |

| Repeated work | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 0.185 | 3.533 | 0.149 | 1.799 | 0.180 | +2.9% |
| integers | 28.430 | 23.555 | 28.058 | 10.279 | 33.716 | -15.7% |
| fibonacci | 221.845 | 80.022 | 142.454 | 530.212 | 224.042 | -1.0% |
| floats | 13.872 | 24.605 | 27.194 | 75.207 | 16.963 | -18.2% |
| sieve | 20.504 | 11.389 | 11.352 | 32.842 | 20.366 | +0.7% |
| blocks | 10.565 | 19.418 | 52.183 | 52.511 | 25.114 | -57.9% |
| objects | 28.524 | 17.415 | 24.327 | 44.181 | 42.117 | -32.3% |
| hashes | 49.344 | 24.241 | 34.630 | 52.475 | 50.002 | -1.3% |
| words | 55.477 | 29.248 | 40.667 | 51.287 | 55.872 | -0.7% |
| allocations | 28.156 | 16.370 | 19.740 | 52.443 | 29.205 | -3.6% |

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

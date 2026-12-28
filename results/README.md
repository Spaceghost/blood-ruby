# Local Ruby comparison

Measured on 2026-12-28 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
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
| startup | 2.427 → 2.488 | +2.5% | 0.265 → 0.264 | -0.7% | 6.621 → 6.918 | +4.5% |
| integers | 42.089 → 39.038 | -7.2% | 45.019 → 35.956 | -20.1% | 6.500 → 6.910 | +6.3% |
| fibonacci | 291.263 → 289.926 | -0.5% | 313.338 → 293.318 | -6.4% | 6.566 → 6.918 | +5.4% |
| floats | 24.655 → 20.957 | -15.0% | 20.833 → 18.958 | -9.0% | 6.629 → 6.918 | +4.4% |
| sieve | 26.303 → 24.883 | -5.4% | 24.456 → 23.787 | -2.7% | 8.234 → 8.535 | +3.7% |
| blocks | 34.078 → 14.363 | -57.9% | 35.860 → 13.855 | -61.4% | 9.191 → 9.539 | +3.8% |
| objects | 59.730 → 41.735 | -30.1% | 52.885 → 38.051 | -28.0% | 6.754 → 7.043 | +4.3% |
| hashes | 67.955 → 63.267 | -6.9% | 63.003 → 61.987 | -1.6% | 7.129 → 7.035 | -1.3% |
| words | 73.799 → 83.312 | +12.9% | 68.356 → 80.044 | +17.1% | 7.121 → 7.543 | +5.9% |
| allocations | 33.762 → 34.962 | +3.6% | 36.330 → 32.521 | -10.5% | 7.129 → 7.414 | +4.0% |

Previous binary SHA-256 `493efde031186551f8e00671469a472ee26dc01b48bef454390d394116e6ce2f`.

The raw files include child CPU milliseconds (user plus system time).
Comparing those with wall time helps spot scheduling delays.

## Single invocation

Median wall time in milliseconds per process over 15 samples, with
2 warm-up rounds. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 2.488 | 41.167 | 2.047 | 21.245 | 0.06× |
| [integers](../bench/integers.rb) | 39.038 | 72.146 | 37.945 | 33.767 | 0.54× |
| [fibonacci](../bench/fibonacci.rb) | 289.926 | 144.010 | 197.729 | 687.602 | 2.01× |
| [floats](../bench/floats.rb) | 20.957 | 67.673 | 35.807 | 115.087 | 0.31× |
| [sieve](../bench/sieve.rb) | 24.883 | 59.226 | 17.389 | 61.583 | 0.42× |
| [blocks](../bench/blocks.rb) | 14.363 | 64.913 | 68.746 | 90.805 | 0.22× |
| [objects](../bench/objects.rb) | 41.735 | 57.311 | 31.010 | 75.586 | 0.73× |
| [hashes](../bench/hashes.rb) | 63.267 | 69.417 | 47.203 | 83.647 | 0.91× |
| [words](../bench/words.rb) | 83.312 | 86.410 | 49.703 | 90.561 | 0.96× |
| [allocations](../bench/allocations.rb) | 34.962 | 61.200 | 24.854 | 101.630 | 0.57× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.264 | 3.673 | 0.205 | 2.747 | 0.07× |
| [integers](../bench/integers.rb) | 35.956 | 27.838 | 36.282 | 13.664 | 1.29× |
| [fibonacci](../bench/fibonacci.rb) | 293.318 | 97.085 | 176.419 | 733.402 | 3.02× |
| [floats](../bench/floats.rb) | 18.958 | 29.489 | 33.219 | 96.059 | 0.64× |
| [sieve](../bench/sieve.rb) | 23.787 | 12.299 | 14.450 | 41.775 | 1.93× |
| [blocks](../bench/blocks.rb) | 13.855 | 22.904 | 65.897 | 61.467 | 0.60× |
| [objects](../bench/objects.rb) | 38.051 | 22.553 | 27.162 | 54.462 | 1.69× |
| [hashes](../bench/hashes.rb) | 61.987 | 30.354 | 54.833 | 63.687 | 2.04× |
| [words](../bench/words.rb) | 80.044 | 36.433 | 45.412 | 58.572 | 2.20× |
| [allocations](../bench/allocations.rb) | 32.521 | 20.453 | 26.095 | 60.040 | 1.59× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 6.92 | 12.82 | 3.86 | 19.39 |
| integers | 6.91 | 12.79 | 3.86 | 19.51 |
| fibonacci | 6.92 | 12.96 | 3.92 | 19.51 |
| floats | 6.92 | 12.90 | 3.85 | 19.52 |
| sieve | 8.54 | 13.62 | 4.43 | 22.73 |
| blocks | 9.54 | 14.18 | 5.24 | 22.65 |
| objects | 7.04 | 12.78 | 3.92 | 19.69 |
| hashes | 7.04 | 12.82 | 3.92 | 19.63 |
| words | 7.54 | 16.18 | 3.86 | 25.79 |
| allocations | 7.41 | 14.96 | 3.91 | 29.30 |

## CPU time

Median user plus system milliseconds per program, excluding time
waiting to be scheduled. Repeated runs divide by the repetition count.
The last two columns compare Blood Ruby to its previous release.
Positive changes mean more CPU time.

| Single invocation | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 1.747 | 35.727 | 1.448 | 17.938 | 1.670 | +4.6% |
| integers | 30.308 | 55.802 | 29.490 | 26.489 | 35.290 | -14.1% |
| fibonacci | 224.975 | 113.357 | 143.859 | 559.246 | 227.347 | -1.0% |
| floats | 15.866 | 56.999 | 28.800 | 91.371 | 18.648 | -14.9% |
| sieve | 22.167 | 43.659 | 12.784 | 50.944 | 22.006 | +0.7% |
| blocks | 12.239 | 52.101 | 54.271 | 70.748 | 26.679 | -54.1% |
| objects | 29.877 | 49.504 | 25.994 | 60.238 | 43.864 | -31.9% |
| hashes | 50.956 | 56.203 | 36.060 | 67.256 | 52.870 | -3.6% |
| words | 58.072 | 63.542 | 42.531 | 70.317 | 58.275 | -0.3% |
| allocations | 30.601 | 51.447 | 20.540 | 77.855 | 30.993 | -1.3% |

| Repeated work | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 0.190 | 3.500 | 0.150 | 1.775 | 0.180 | +5.3% |
| integers | 28.136 | 23.498 | 28.107 | 10.342 | 33.685 | -16.5% |
| fibonacci | 220.889 | 79.698 | 142.330 | 529.815 | 224.735 | -1.7% |
| floats | 14.201 | 24.718 | 27.173 | 75.076 | 16.947 | -16.2% |
| sieve | 20.449 | 11.370 | 11.358 | 32.956 | 20.399 | +0.2% |
| blocks | 10.581 | 19.736 | 52.376 | 52.566 | 25.278 | -58.1% |
| objects | 28.126 | 17.528 | 24.347 | 44.034 | 42.121 | -33.2% |
| hashes | 49.053 | 24.247 | 34.590 | 52.402 | 50.307 | -2.5% |
| words | 56.311 | 29.073 | 40.921 | 51.769 | 55.901 | +0.7% |
| allocations | 27.927 | 16.406 | 19.501 | 52.082 | 29.494 | -5.3% |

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

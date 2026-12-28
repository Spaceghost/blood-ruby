# Local Ruby comparison

Measured on 2026-12-28 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.14.0 (Blood Ruby interpreter)`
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

## Blood Ruby 0.13.0 to 0.14.0

Both binaries ran the same scripts back to back, reversing order each round.
Negative percentages mean less elapsed time or memory. Each change uses the
ratio of the two medians. Small changes can come from noise on the shared host.

| Program | Single ms 0.13.0 → 0.14.0 | Change | Repeated ms 0.13.0 → 0.14.0 | Change | Peak MiB 0.13.0 → 0.14.0 | Change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 2.087 → 1.977 | -5.3% | 0.222 → 0.225 | +1.3% | 6.793 → 6.805 | +0.2% |
| integers | 31.882 → 33.149 | +4.0% | 28.614 → 31.274 | +9.3% | 6.898 → 6.793 | -1.5% |
| fibonacci | 232.533 → 203.974 | -12.3% | 224.643 → 187.989 | -16.3% | 6.910 → 6.992 | +1.2% |
| floats | 16.356 → 13.604 | -16.8% | 14.260 → 11.574 | -18.8% | 6.918 → 6.992 | +1.1% |
| sieve | 23.048 → 23.550 | +2.2% | 20.571 → 21.228 | +3.2% | 8.543 → 8.430 | -1.3% |
| blocks | 13.395 → 13.508 | +0.8% | 10.542 → 10.501 | -0.4% | 9.660 → 9.734 | +0.8% |
| objects | 31.516 → 32.197 | +2.2% | 28.057 → 28.587 | +1.9% | 7.168 → 7.055 | -1.6% |
| hashes | 51.438 → 50.961 | -0.9% | 48.765 → 47.998 | -1.6% | 6.910 → 7.102 | +2.8% |
| words | 58.122 → 60.416 | +3.9% | 54.577 → 55.594 | +1.9% | 7.535 → 7.480 | -0.7% |
| allocations | 32.642 → 31.104 | -4.7% | 27.711 → 28.277 | +2.0% | 7.547 → 7.617 | +0.9% |

Previous binary SHA-256 `81b223ef1a5adffc2a0277ed8960620344dbe1572c9b0843e8f0544d381a2f9b`.

The raw files include child CPU milliseconds (user plus system time).
Comparing those with wall time helps spot scheduling delays.

## Single invocation

Median wall time in milliseconds per process over 15 samples, with
2 warm-up rounds. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 1.977 | 35.428 | 1.871 | 20.040 | 0.06× |
| [integers](../bench/integers.rb) | 33.149 | 56.110 | 31.338 | 26.970 | 0.59× |
| [fibonacci](../bench/fibonacci.rb) | 203.974 | 114.166 | 149.941 | 572.315 | 1.79× |
| [floats](../bench/floats.rb) | 13.604 | 58.340 | 30.220 | 96.241 | 0.23× |
| [sieve](../bench/sieve.rb) | 23.550 | 43.573 | 13.411 | 51.285 | 0.54× |
| [blocks](../bench/blocks.rb) | 13.508 | 51.347 | 56.408 | 77.401 | 0.26× |
| [objects](../bench/objects.rb) | 32.197 | 51.492 | 26.569 | 60.776 | 0.63× |
| [hashes](../bench/hashes.rb) | 50.961 | 59.143 | 37.143 | 69.916 | 0.86× |
| [words](../bench/words.rb) | 60.416 | 63.283 | 43.540 | 71.586 | 0.95× |
| [allocations](../bench/allocations.rb) | 31.104 | 55.060 | 20.860 | 81.729 | 0.56× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.225 | 3.493 | 0.191 | 1.780 | 0.06× |
| [integers](../bench/integers.rb) | 31.274 | 24.095 | 28.197 | 10.935 | 1.30× |
| [fibonacci](../bench/fibonacci.rb) | 187.989 | 105.635 | 141.798 | 524.835 | 1.78× |
| [floats](../bench/floats.rb) | 11.574 | 25.019 | 27.429 | 76.713 | 0.46× |
| [sieve](../bench/sieve.rb) | 21.228 | 11.676 | 11.394 | 32.938 | 1.82× |
| [blocks](../bench/blocks.rb) | 10.501 | 19.432 | 52.153 | 54.108 | 0.54× |
| [objects](../bench/objects.rb) | 28.587 | 17.692 | 24.503 | 42.960 | 1.62× |
| [hashes](../bench/hashes.rb) | 47.998 | 23.914 | 34.654 | 51.364 | 2.01× |
| [words](../bench/words.rb) | 55.594 | 30.070 | 40.601 | 51.885 | 1.85× |
| [allocations](../bench/allocations.rb) | 28.277 | 16.275 | 19.296 | 51.548 | 1.74× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 6.80 | 12.76 | 3.73 | 19.54 |
| integers | 6.79 | 12.63 | 3.75 | 19.68 |
| fibonacci | 6.99 | 12.79 | 3.79 | 19.64 |
| floats | 6.99 | 12.94 | 3.74 | 19.68 |
| sieve | 8.43 | 13.62 | 4.48 | 22.78 |
| blocks | 9.73 | 14.02 | 5.11 | 25.43 |
| objects | 7.05 | 12.83 | 3.61 | 19.67 |
| hashes | 7.10 | 12.83 | 3.79 | 19.80 |
| words | 7.48 | 15.97 | 3.73 | 25.66 |
| allocations | 7.62 | 14.90 | 3.61 | 29.59 |

## CPU time

Median user plus system milliseconds per program, excluding time
waiting to be scheduled. Repeated runs divide by the repetition count.
The last two columns compare Blood Ruby to its previous release.
Positive changes mean more CPU time.

| Single invocation | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 1.594 | 34.423 | 1.412 | 17.428 | 1.699 | -6.2% |
| integers | 32.442 | 54.395 | 29.358 | 26.339 | 29.864 | +8.6% |
| fibonacci | 188.521 | 110.455 | 142.928 | 546.294 | 221.221 | -14.8% |
| floats | 13.028 | 56.017 | 28.610 | 91.502 | 15.748 | -17.3% |
| sieve | 22.620 | 42.254 | 12.686 | 50.366 | 22.058 | +2.5% |
| blocks | 12.004 | 50.510 | 53.936 | 74.713 | 12.203 | -1.6% |
| objects | 29.712 | 48.719 | 25.801 | 59.015 | 29.645 | +0.2% |
| hashes | 49.615 | 55.158 | 35.793 | 66.471 | 50.347 | -1.5% |
| words | 57.332 | 61.977 | 42.003 | 69.492 | 56.775 | +1.0% |
| allocations | 30.235 | 50.417 | 20.296 | 75.881 | 30.123 | +0.4% |

| Repeated work | blood-ruby | CRuby | mruby | ZRuby | Previous VM | CPU change |
|---|---:|---:|---:|---:|---:|---:|
| startup | 0.178 | 3.406 | 0.146 | 1.700 | 0.176 | +1.2% |
| integers | 30.800 | 23.339 | 27.922 | 10.823 | 28.382 | +8.5% |
| fibonacci | 185.996 | 79.734 | 140.954 | 515.277 | 222.537 | -16.4% |
| floats | 11.442 | 24.645 | 27.038 | 75.946 | 14.116 | -18.9% |
| sieve | 20.974 | 11.206 | 11.279 | 32.604 | 20.288 | +3.4% |
| blocks | 10.388 | 19.271 | 51.881 | 53.022 | 10.415 | -0.3% |
| objects | 28.189 | 17.228 | 24.265 | 42.562 | 27.864 | +1.2% |
| hashes | 47.798 | 23.743 | 34.234 | 50.346 | 48.389 | -1.2% |
| words | 55.318 | 28.507 | 40.043 | 50.924 | 54.307 | +1.9% |
| allocations | 28.080 | 16.037 | 19.056 | 50.470 | 27.544 | +1.9% |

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

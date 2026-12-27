# Local Ruby comparison

Measured on 2026-12-27 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.10.0 (Blood Ruby interpreter)`
- **CRuby** · `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`
- **mruby** · `mruby 4.1.1 (2026-12-10)`
- **ZRuby** · `zruby 0.0.0 (2026-12-26T11:42:26-08:00 HEAD 90b93e3) [x86_64-linux]`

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
| [startup](../bench/startup.rb) | 1.887 | 36.743 | 1.737 | 19.514 | 0.05× |
| [integers](../bench/integers.rb) | 45.824 | 55.673 | 29.940 | 26.710 | 0.82× |
| [fibonacci](../bench/fibonacci.rb) | 415.863 | 113.243 | 143.660 | 579.752 | 3.67× |
| [floats](../bench/floats.rb) | 61.516 | 56.743 | 29.023 | 94.309 | 1.08× |
| [sieve](../bench/sieve.rb) | 24.340 | 42.856 | 13.148 | 50.295 | 0.57× |
| [blocks](../bench/blocks.rb) | 32.130 | 52.286 | 55.435 | 70.669 | 0.61× |
| [objects](../bench/objects.rb) | 54.587 | 49.209 | 26.308 | 60.360 | 1.11× |
| [hashes](../bench/hashes.rb) | 64.587 | 55.683 | 37.357 | 68.284 | 1.16× |
| [words](../bench/words.rb) | 75.082 | 63.324 | 45.099 | 70.210 | 1.19× |
| [allocations](../bench/allocations.rb) | 29.171 | 52.124 | 20.681 | 77.400 | 0.56× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.180 | 4.010 | 0.207 | 2.059 | 0.04× |
| [integers](../bench/integers.rb) | 44.114 | 23.625 | 28.652 | 10.313 | 1.87× |
| [fibonacci](../bench/fibonacci.rb) | 409.398 | 89.349 | 145.271 | 545.553 | 4.58× |
| [floats](../bench/floats.rb) | 63.466 | 25.600 | 28.826 | 78.832 | 2.48× |
| [sieve](../bench/sieve.rb) | 24.149 | 11.688 | 12.253 | 34.698 | 2.07× |
| [blocks](../bench/blocks.rb) | 28.542 | 20.274 | 56.146 | 53.360 | 1.41× |
| [objects](../bench/objects.rb) | 53.701 | 18.028 | 25.161 | 45.208 | 2.98× |
| [hashes](../bench/hashes.rb) | 64.682 | 24.377 | 35.538 | 51.224 | 2.65× |
| [words](../bench/words.rb) | 70.426 | 31.691 | 48.165 | 51.941 | 2.22× |
| [allocations](../bench/allocations.rb) | 27.616 | 16.685 | 20.133 | 56.483 | 1.66× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 5.86 | 12.92 | 3.80 | 19.55 |
| integers | 5.85 | 12.77 | 3.67 | 19.81 |
| fibonacci | 5.93 | 12.93 | 3.72 | 19.68 |
| floats | 5.86 | 13.02 | 4.02 | 19.80 |
| sieve | 7.42 | 13.64 | 4.55 | 22.77 |
| blocks | 8.42 | 14.03 | 5.11 | 22.94 |
| objects | 6.05 | 12.83 | 3.92 | 19.93 |
| hashes | 6.42 | 12.85 | 3.80 | 19.92 |
| words | 6.62 | 16.13 | 3.72 | 25.86 |
| allocations | 6.62 | 14.97 | 3.80 | 29.65 |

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

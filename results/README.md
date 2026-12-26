# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.9.0 (Blood Ruby interpreter)`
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
| [startup](../bench/startup.rb) | 1.658 | 33.822 | 1.655 | 16.789 | 0.05× |
| [integers](../bench/integers.rb) | 46.641 | 54.075 | 29.687 | 25.295 | 0.86× |
| [fibonacci](../bench/fibonacci.rb) | 420.566 | 109.797 | 143.529 | 557.082 | 3.83× |
| [floats](../bench/floats.rb) | 60.040 | 54.945 | 28.797 | 90.249 | 1.09× |
| [sieve](../bench/sieve.rb) | 24.336 | 41.628 | 13.021 | 49.406 | 0.58× |
| [blocks](../bench/blocks.rb) | 28.907 | 49.483 | 53.655 | 67.760 | 0.58× |
| [objects](../bench/objects.rb) | 53.488 | 48.001 | 26.165 | 58.365 | 1.11× |
| [hashes](../bench/hashes.rb) | 62.130 | 54.266 | 36.059 | 66.628 | 1.14× |
| [words](../bench/words.rb) | 65.953 | 60.490 | 41.682 | 68.022 | 1.09× |
| [allocations](../bench/allocations.rb) | 27.789 | 48.883 | 20.482 | 74.691 | 0.57× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.166 | 3.358 | 0.185 | 1.721 | 0.05× |
| [integers](../bench/integers.rb) | 45.000 | 23.376 | 28.072 | 10.212 | 1.93× |
| [fibonacci](../bench/fibonacci.rb) | 414.857 | 81.053 | 141.815 | 527.634 | 5.12× |
| [floats](../bench/floats.rb) | 58.639 | 24.631 | 27.061 | 75.184 | 2.38× |
| [sieve](../bench/sieve.rb) | 22.769 | 11.230 | 11.389 | 32.956 | 2.03× |
| [blocks](../bench/blocks.rb) | 28.412 | 19.332 | 51.865 | 51.347 | 1.47× |
| [objects](../bench/objects.rb) | 51.830 | 17.315 | 24.492 | 43.416 | 2.99× |
| [hashes](../bench/hashes.rb) | 59.635 | 24.161 | 34.307 | 50.539 | 2.47× |
| [words](../bench/words.rb) | 64.002 | 28.563 | 39.987 | 50.522 | 2.24× |
| [allocations](../bench/allocations.rb) | 26.049 | 15.995 | 19.185 | 51.532 | 1.63× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 5.16 | 12.83 | 3.88 | 19.56 |
| integers | 5.22 | 12.81 | 3.80 | 19.68 |
| fibonacci | 5.17 | 12.94 | 3.73 | 19.77 |
| floats | 5.16 | 12.98 | 3.86 | 19.80 |
| sieve | 6.80 | 13.71 | 4.61 | 22.82 |
| blocks | 7.73 | 14.21 | 5.11 | 22.94 |
| objects | 5.29 | 12.88 | 3.72 | 19.79 |
| hashes | 5.60 | 12.85 | 3.92 | 19.94 |
| words | 6.30 | 16.21 | 3.85 | 25.85 |
| allocations | 5.84 | 14.79 | 3.73 | 29.60 |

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

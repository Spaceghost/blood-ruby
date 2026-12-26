# Local Ruby comparison

Measured on 2026-12-26 UTC with Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, x86_64,
Linux 7.1.10-200.fc44.x86_64. Each timing child inherited affinity to logical CPU 3.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

- **blood-ruby** · `blood-ruby 0.7.0 (Blood Ruby interpreter)`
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
| [startup](../bench/startup.rb) | 1.643 | 34.123 | 1.668 | 17.198 | 0.05× |
| [integers](../bench/integers.rb) | 44.456 | 54.854 | 29.663 | 25.532 | 0.81× |
| [fibonacci](../bench/fibonacci.rb) | 395.411 | 110.464 | 143.087 | 558.535 | 3.58× |
| [floats](../bench/floats.rb) | 55.267 | 55.299 | 28.868 | 90.980 | 1.00× |
| [sieve](../bench/sieve.rb) | 24.250 | 42.120 | 13.109 | 50.203 | 0.58× |
| [blocks](../bench/blocks.rb) | 29.695 | 49.915 | 53.941 | 68.150 | 0.59× |
| [objects](../bench/objects.rb) | 53.610 | 48.089 | 26.255 | 58.861 | 1.11× |
| [hashes](../bench/hashes.rb) | 58.557 | 54.611 | 36.001 | 66.024 | 1.07× |
| [words](../bench/words.rb) | 65.468 | 61.772 | 42.140 | 67.833 | 1.06× |
| [allocations](../bench/allocations.rb) | 28.476 | 49.302 | 20.468 | 75.431 | 0.58× |

## Repeated work

Median milliseconds per repetition over 7 fresh processes after
1 warm-up round. Each process parses the script once inside a
`10.times do ... end` loop and runs its body 10 times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

| Workload | blood-ruby | CRuby | mruby | ZRuby | blood-ruby / CRuby |
|---|---:|---:|---:|---:|---:|
| [startup](../bench/startup.rb) | 0.167 | 3.377 | 0.188 | 1.747 | 0.05× |
| [integers](../bench/integers.rb) | 45.242 | 23.449 | 28.078 | 10.262 | 1.93× |
| [fibonacci](../bench/fibonacci.rb) | 400.416 | 80.812 | 141.683 | 529.898 | 4.95× |
| [floats](../bench/floats.rb) | 53.638 | 24.661 | 27.153 | 75.071 | 2.18× |
| [sieve](../bench/sieve.rb) | 22.676 | 11.225 | 11.415 | 32.724 | 2.02× |
| [blocks](../bench/blocks.rb) | 27.765 | 19.343 | 51.864 | 51.373 | 1.44× |
| [objects](../bench/objects.rb) | 52.322 | 17.501 | 24.380 | 43.482 | 2.99× |
| [hashes](../bench/hashes.rb) | 56.111 | 23.729 | 34.592 | 50.671 | 2.36× |
| [words](../bench/words.rb) | 63.305 | 28.713 | 40.025 | 50.728 | 2.20× |
| [allocations](../bench/allocations.rb) | 26.865 | 16.036 | 19.326 | 51.585 | 1.68× |

## Peak resident memory

Median peak RSS in MiB from 3 separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

| Workload | blood-ruby | CRuby | mruby | ZRuby |
|---|---:|---:|---:|---:|
| startup | 5.43 | 12.88 | 3.91 | 19.61 |
| integers | 5.48 | 12.86 | 3.73 | 19.69 |
| fibonacci | 5.43 | 12.93 | 3.73 | 19.68 |
| floats | 5.37 | 12.94 | 4.05 | 19.80 |
| sieve | 6.80 | 13.54 | 4.66 | 22.77 |
| blocks | 8.12 | 14.14 | 5.10 | 22.87 |
| objects | 5.43 | 12.86 | 3.68 | 19.93 |
| hashes | 5.80 | 12.90 | 3.91 | 19.86 |
| words | 6.18 | 16.21 | 3.74 | 26.03 |
| allocations | 6.12 | 15.10 | 3.80 | 29.73 |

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

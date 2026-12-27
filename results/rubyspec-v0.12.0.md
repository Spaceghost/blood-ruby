# RubySpec comparison baseline for Blood Ruby 0.12.0

We reran the [0.12.0 release binary](https://github.com/Spaceghost/blood-ruby/releases/tag/v0.12.0) through the 0.13 test harness, with a 60-second limit per file on both runtimes. It loads JSON after the examples finish, so the reporter no longer adds `to_json` to `Object` during tests. The [original report](https://github.com/Spaceghost/blood-ruby/blob/v0.12.0/results/rubyspec.md) and its [original counts](rubyspec-v0.12.0-as-published.json) remain available.

The rerun recorded 24,985 shared passes and 25,115 raw passes. The original
report recorded 24,983 and 25,114. The 0.12 condition-variable test for
termination after signaling passed in this run and errored in another.
The 0.13 runtime delays interruption until the sleeper owns the mutex again.
Both runs kept the same 3,798-file inventory.

[Per-file counts](rubyspec-v0.12.0.json) · [Run the suite](../tools/rubyspec/README.md) · [Bootstrap checks](README.md)

On 2026-12-27 UTC, Blood Ruby 0.12.0 passed **25,115 examples** across a scan
of 3,798 upstream files. **24,985 examples** passed on both engines
in complete files with the same description, occurrence and number of expectations.
This stricter count can exclude generated names and implementation-specific behavior.

The run uses [ruby/spec `1f4ffec63`](https://github.com/ruby/spec/tree/1f4ffec63aff64c3c1bf494a55e8b79b4d4063ea) and [ruby/mspec `521207f31`](https://github.com/ruby/mspec/tree/521207f313abfaffd56dca274475c56012f90221). Both engines run the same files through MSpec 1.8.0.
CRuby 3.4.13 is the reference for Blood Ruby's Ruby 3.4.0 target.
The [raw counts](rubyspec-v0.12.0.json) identify each file, the tested executable, harness and container by digest.

| Suite | Engine | Files | Pass | Fail | Error | Skipped | Incomplete files |
|---|---|---:|---:|---:|---:|---:|---:|
| language | CRuby | 80 | 2,938 | 0 | 0 | 6 | 0 |
| language | Blood Ruby | 80 | 2,047 | 237 | 126 | 6 | 7 |
| core | CRuby | 2,159 | 23,130 | 4 | 4 | 90 | 0 |
| core | Blood Ruby | 2,159 | 18,797 | 1,428 | 2,775 | 89 | 10 |
| library | CRuby | 1,527 | 6,913 | 4 | 0 | 254 | 0 |
| library | Blood Ruby | 1,527 | 4,112 | 184 | 1,679 | 237 | 129 |
| command_line | CRuby | 32 | 174 | 0 | 0 | 0 | 0 |
| command_line | Blood Ruby | 32 | 159 | 14 | 1 | 0 | 0 |
| **Total** | CRuby | 3,798 | 33,155 | 8 | 4 | 350 | 0 |
| **Total** | Blood Ruby | 3,798 | 25,115 | 1,863 | 4,581 | 332 | 146 |

Pass, fail, error and skipped count **examples**. Failure means an expectation failed or was missing.
Error means an exception escaped the example or its setup or teardown. A skip or an unimplemented
example receives no pass. MSpec applies its version and platform guards, so the two engines can
run different numbers of examples. Examples reported before a file-level error remain in the totals.
No percentage of full Ruby compatibility follows from these counts.

## File outcomes

| Engine | Outside-example errors | Runner errors | Timeouts | Signals | Empty complete files | Expectations |
|---|---:|---:|---:|---:|---:|---:|
| CRuby | 0 | 0 | 0 | 0 | 164 | 143,656 |
| Blood Ruby | 146 | 0 | 0 | 0 | 165 | 111,063 |

The first four columns sum to incomplete files. These include load or parse errors, errors in
shared setup, missing or inconsistent event streams, wall timeouts and processes stopped by
signals. An empty complete file emitted no examples, often because of a guard.

## Selected core directories

| Directory | CRuby passes | Blood Ruby passes | Shared passes |
|---|---:|---:|---:|
| `core/string` | 3,930 | 3,520 | 3,519 |
| `core/array` | 2,877 | 2,615 | 2,615 |
| `core/hash` | 562 | 405 | 405 |
| `core/integer` | 598 | 507 | 507 |
| `core/regexp` | 258 | 197 | 197 |
| `core/thread` | 378 | 233 | 230 |

Each file runs in a fresh process with a 60-second limit in a network-disabled,
read-only Linux container. Some specs need unavailable OS features, subprocesses, writable
fixtures or optional libraries. The run covers language, core, standard library and command
line. The separate security and optional suites are outside its scope.

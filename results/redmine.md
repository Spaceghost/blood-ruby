# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`280337a`](https://github.com/Spaceghost/blood-ruby/commit/280337ae51ef0bfc091ce24eac70de9e3b315b45) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **redmine** stopped at `railties-7.2.4/lib/rails.rb:3: cannot load such file -- pathname (LoadError)`.
- **inflector** stopped at `concurrent-ruby-1.3.8/lib/concurrent-ruby/concurrent/map.rb:1: cannot load such file -- thread (LoadError)`.

A syntax check compiles the file without loading its dependencies. Each denominator counts
files accepted by CRuby `-c`. The Redmine generator template containing ERB tags fails
that check and is excluded.

| Corpus | Compiled by blood-ruby | Excluded by CRuby |
|---|---:|---:|
| redmine | 348 / 348 | 1 |
| activesupport | 281 / 281 | 0 |
| railties | 151 / 151 | 0 |

Both interpreters run [the same workloads](../tools/rails/workload.rb) against the original
Redmine and ActiveSupport source files. The driver compares their answers before accepting
timings. CRuby runs with RubyGems disabled and no JIT. These are individual library calls.

| Workload | CRuby fresh ms | blood-ruby fresh ms | CRuby warm µs | blood-ruby warm µs |
|---|---:|---:|---:|---:|
| permissions | 10.419 | 2.528 | 3.864 | 9.749 |
| diff | 11.059 | 2.865 | 15.851 | 49.853 |
| text | 10.467 | 2.726 | 11.497 | 14.273 |
| grouping | 10.235 | 2.310 | 4.338 | 5.046 |
| concern | 10.147 | 2.470 | 0.747 | 1.851 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first pair and report the median of nine subsequent pairs in alternating order.
Warm times are medians of 18 samples from two processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 225,719 comparisons against the original methods.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3390 | 1070 | 3.17× | 7.64 → 2.00 |
| `camelize` | 139 | 2273 | 1084 | 2.10× | 6.60 → 2.00 |
| `humanize` | 72 | 5168 | 1062 | 4.86× | 13.83 → 2.00 |
| `blank?` | 6822 | 197 | 121 | 1.62× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 461 | 132 | 3.48× | 0.35 → 0.35 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2523.57 | 2573.87 |
| `/` | 15.86 | 15.98 |
| `/login` | 11.96 | 11.74 |
| `/projects` | 42.49 | 42.56 |
| `/issues` | 60.82 | 57.65 |
| `/issues/1` | 79.75 | 76.51 |
| `/projects/ecookbook` | 33.83 | 32.46 |
| **Six-page round** | **250.25** | **243.17** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

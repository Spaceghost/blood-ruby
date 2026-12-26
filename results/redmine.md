# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`81536de`](https://github.com/Spaceghost/blood-ruby/commit/81536de26f813b3870e81d0b9969e4d96a3e80f2) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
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
| permissions | 10.594 | 2.638 | 3.804 | 9.403 |
| diff | 11.061 | 2.875 | 15.707 | 49.771 |
| text | 10.336 | 2.604 | 11.760 | 14.267 |
| grouping | 10.231 | 2.392 | 4.326 | 4.992 |
| concern | 10.488 | 2.558 | 0.759 | 1.792 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first pair and report the median of nine subsequent pairs in alternating order.
Warm times are medians of 18 samples from two processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 122,553 comparisons against the original methods.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3317 | 661 | 5.02× | 7.64 → 1.00 |
| `camelize` | 139 | 2398 | 703 | 3.41× | 6.60 → 1.00 |
| `blank?` | 6822 | 208 | 114 | 1.82× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 470 | 130 | 3.61× | 0.35 → 0.35 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2622.13 | 2644.21 |
| `/` | 16.45 | 17.14 |
| `/login` | 12.55 | 12.56 |
| `/projects` | 42.91 | 44.97 |
| `/issues` | 60.41 | 61.62 |
| `/issues/1` | 79.52 | 80.34 |
| `/projects/ecookbook` | 34.22 | 35.26 |
| **Six-page round** | **251.70** | **259.54** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. There was no overall page speedup in this run. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

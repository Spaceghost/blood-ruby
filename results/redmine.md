# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`a8f119c`](https://github.com/Spaceghost/blood-ruby/commit/a8f119c8a298d64c2f339b59a79dff3995f6aa2e) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **redmine** stopped at `railties-7.2.4/lib/rails.rb:3: cannot load such file -- pathname (LoadError)`.
- **inflector** returned the reference output.

Blood Ruby matched CRuby on **3,328 results in each mode**.
The [comparison script](../tools/rails/inflections.rb) calls 13 Rails inflector operations on
256 model paths, fixture table names and class-name forms.
Both VMs ran unmodified Rails first. Blood Ruby repeated the checks with the two installed
gems enabled. The inflector timing below combines four naming calls per iteration.

A [separate install test](../tools/rails/vm-adapter.rb) matched all **65 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
20 methods, with the adapter enabled, and again after disabling it.
The test also checks custom inflections, CGI form encoding and an ERB template.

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
| permissions | 10.506 | 2.823 | 3.797 | 9.976 |
| diff | 10.861 | 3.004 | 16.719 | 52.270 |
| text | 10.573 | 2.923 | 11.313 | 15.815 |
| grouping | 10.524 | 2.657 | 4.317 | 5.459 |
| concern | 10.117 | 2.649 | 0.759 | 1.991 |
| inflector | 22.965 | 23.824 | 50.370 | 372.094 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first pair and report the median of nine subsequent pairs in alternating order.
Warm times are medians of 18 samples from two processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
| text | 2.923 | 25.543 | 15.815 | 2.612 | 6.06× |
| inflector | 23.824 | 26.180 | 372.094 | 126.120 | 2.95× |

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 297,670 comparisons against the original methods.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3410 | 1040 | 3.28× | 7.64 → 2.00 |
| `camelize` | 139 | 2280 | 1076 | 2.12× | 6.60 → 2.00 |
| `humanize` | 72 | 4958 | 1037 | 4.78× | 13.83 → 2.00 |
| `pluralize` | 353 | 14682 | 3208 | 4.58× | 7.20 → 2.00 |
| `singularize` | 326 | 17294 | 3294 | 5.25× | 7.12 → 2.00 |
| `blank?` | 6822 | 193 | 115 | 1.67× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 449 | 128 | 3.51× | 0.35 → 0.35 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2564.63 | 2652.10 |
| `/` | 16.28 | 16.69 |
| `/login` | 12.06 | 12.14 |
| `/projects` | 43.95 | 44.64 |
| `/issues` | 58.94 | 60.72 |
| `/issues/1` | 79.13 | 81.00 |
| `/projects/ecookbook` | 33.60 | 34.85 |
| **Six-page round** | **250.22** | **253.93** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. There was no overall page speedup in this run. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`966d297`](https://github.com/Spaceghost/blood-ruby/commit/966d297ea7e576908d058c81d28fcbd51dbd0875) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **redmine** stopped at `activesupport-7.2.4/lib/active_support/core_ext/object/json.rb:6: cannot load such file -- ipaddr (LoadError)`.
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

The [YAML comparison](../tools/rails/locales.rb) loads all **50 Redmine locale files** on each engine. It checks the order and nesting of 71,463 keys and the types and bytes of 71,223 scalar values. The two outputs match byte for byte.

The [decimal comparison](../tools/rails/decimal.rb) uses the bundle's **BigDecimal 4.1.4** and ActiveSupport conversions. Blood Ruby matched CRuby using both the shared bundle and a fresh local installation. The engines produced identical bytes for 11 rows covering prices, rounding, coercion, special values, quotient types, formatting, powers and square roots.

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
| permissions | 12.008 | 4.701 | 3.844 | 10.442 |
| diff | 11.814 | 4.264 | 15.527 | 56.757 |
| text | 11.293 | 3.661 | 11.529 | 16.495 |
| grouping | 10.794 | 3.200 | 4.283 | 6.007 |
| concern | 11.038 | 3.297 | 0.749 | 2.148 |
| inflector | 23.185 | 24.918 | 50.790 | 399.972 |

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
| text | 3.661 | 27.015 | 16.495 | 2.765 | 5.97× |
| inflector | 24.918 | 27.736 | 399.972 | 133.865 | 2.99× |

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
| `underscore` | 855 | 3343 | 1126 | 2.97× | 7.64 → 2.00 |
| `camelize` | 139 | 2441 | 1123 | 2.17× | 6.60 → 2.00 |
| `humanize` | 72 | 5105 | 1043 | 4.90× | 13.83 → 2.00 |
| `pluralize` | 353 | 14629 | 3322 | 4.40× | 7.20 → 2.00 |
| `singularize` | 326 | 17029 | 3454 | 4.93× | 7.12 → 2.00 |
| `blank?` | 6822 | 195 | 121 | 1.61× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 470 | 130 | 3.61× | 0.35 → 0.35 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2698.30 | 2654.06 |
| `/` | 17.14 | 16.75 |
| `/login` | 12.72 | 12.27 |
| `/projects` | 46.73 | 44.61 |
| `/issues` | 63.19 | 61.34 |
| `/issues/1` | 85.00 | 81.44 |
| `/projects/ecookbook` | 36.18 | 35.28 |
| **Six-page round** | **269.09** | **255.46** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

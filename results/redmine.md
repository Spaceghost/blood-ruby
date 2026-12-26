# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`2efc3a9`](https://github.com/Spaceghost/blood-ruby/commit/2efc3a9d42cd87025765d8f082e7773c09e37cfe) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **redmine** stopped at `activesupport-7.2.4/lib/active_support/messages/metadata.rb:16: uninitialized constant Marshal (NameError)`.
- **inflector** returned the reference output.

Blood Ruby matched CRuby on **3,328 results in each mode**.
The [comparison script](../tools/rails/inflections.rb) calls 13 Rails inflector operations on
256 model paths, fixture table names and class-name forms.
Both VMs ran unmodified Rails first. Blood Ruby repeated the checks with the two installed
gems enabled. The inflector timing below combines four naming calls per iteration.

A [separate install test](../tools/rails/vm-adapter.rb) matched all **86 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
22 methods, with the adapter enabled, and again after disabling it.
The test also checks Unicode truncation, indentation, custom inflections, CGI form encoding and an ERB template.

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
| permissions | 12.289 | 4.426 | 3.964 | 10.891 |
| diff | 12.749 | 4.010 | 15.748 | 56.430 |
| text | 11.613 | 3.703 | 11.700 | 16.417 |
| grouping | 11.205 | 3.635 | 4.440 | 5.931 |
| concern | 11.331 | 3.270 | 0.761 | 2.158 |
| inflector | 23.724 | 18.609 | 52.258 | 393.971 |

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
| text | 3.703 | 21.121 | 16.417 | 2.675 | 6.14× |
| inflector | 18.609 | 21.573 | 393.971 | 136.755 | 2.88× |

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 356,555 comparisons against the original methods.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,
encodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3357 | 1053 | 3.19× | 7.64 → 2.00 |
| `camelize` | 139 | 2317 | 1053 | 2.20× | 6.60 → 2.00 |
| `humanize` | 72 | 5132 | 1043 | 4.92× | 13.83 → 2.00 |
| `pluralize` | 353 | 14726 | 3280 | 4.49× | 7.20 → 2.00 |
| `singularize` | 326 | 17358 | 3358 | 5.17× | 7.12 → 2.00 |
| `blank?` | 6822 | 194 | 119 | 1.62× | 0.00 → 0.00 |
| `present?` | 2078 | 231 | 200 | 1.16× | 0.00 → 0.00 |
| `presence` | 85 | 292 | 318 | 0.92× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 449 | 175 | 2.57× | 0.35 → 0.35 |
| `html_escape` | 4 | 794 | 606 | 1.31× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 262 | 153 | 1.71× | 0.02 → 0.02 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2667.49 | 2620.44 |
| `/` | 16.59 | 16.64 |
| `/login` | 12.63 | 12.71 |
| `/projects` | 43.56 | 44.77 |
| `/issues` | 60.81 | 60.73 |
| `/issues/1` | 80.40 | 80.64 |
| `/projects/ecookbook` | 34.86 | 34.75 |
| **Six-page round** | **256.61** | **259.61** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. There was no overall page speedup in this run. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

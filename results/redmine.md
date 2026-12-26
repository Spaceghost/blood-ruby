# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`6ee058e`](https://github.com/Spaceghost/blood-ruby/commit/6ee058eb1f2aeb1a8afdc7c9956dd835cc6c0fba) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **Redmine, stock** stopped at `<internal:thread>:360: deadlock; recursive locking (ThreadError)`.
- **Redmine, map adapter** stopped at `/redmine/config/application.rb:18: uninitialized constant Bundler (NameError)`.
- **Concurrent::Map, map adapter** returned the reference output.
- **ActiveSupport::Gzip** returned the reference output.
- **ActiveSupport::Inflector** returned the reference output.

The second boot explicitly loads `blood_ruby/concurrent_map` after the application's
boot file. It moves the default callback outside concurrent-ruby's non-reentrant lock.
The separate map check covers stored false and nil values, a missing key and a repeated
lookup. The gzip check runs Rails' wrapper on 11,000 bytes including UTF-8 and NUL,
then checks the encodings, length and full decompressed content on both engines.

Blood Ruby matched CRuby on **3,328 results in each mode**.
The [comparison script](../tools/rails/inflections.rb) calls 13 Rails inflector operations on
256 model paths, fixture table names and class-name forms.
Both VMs ran unmodified Rails first. Blood Ruby repeated the checks with the two installed
gems enabled. The inflector timing below combines four naming calls per iteration.

A [separate install test](../tools/rails/vm-adapter.rb) matched all **95 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
23 methods, with the adapter enabled, and again after disabling it.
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
| permissions | 11.650 | 4.053 | 3.848 | 10.983 |
| diff | 11.207 | 3.817 | 15.579 | 57.367 |
| text | 11.130 | 3.619 | 11.274 | 16.799 |
| grouping | 10.890 | 3.368 | 4.234 | 6.249 |
| concern | 11.258 | 3.474 | 0.846 | 2.193 |
| inflector | 23.550 | 19.151 | 51.584 | 392.747 |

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
| text | 3.619 | 21.562 | 16.799 | 2.787 | 6.03× |
| inflector | 19.151 | 22.268 | 392.747 | 142.048 | 2.76× |

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 361,807 comparisons against the original methods.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,
encodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3425 | 1046 | 3.27× | 7.64 → 2.00 |
| `camelize` | 139 | 2261 | 1074 | 2.11× | 6.60 → 2.00 |
| `humanize` | 72 | 5262 | 1056 | 4.98× | 13.83 → 2.00 |
| `pluralize` | 353 | 14351 | 2403 | 5.97× | 7.20 → 3.00 |
| `singularize` | 326 | 17191 | 2435 | 7.06× | 7.12 → 3.00 |
| `blank?` | 6822 | 204 | 102 | 2.01× | 0.00 → 0.00 |
| `present?` | 2078 | 242 | 141 | 1.71× | 0.00 → 0.00 |
| `presence` | 85 | 294 | 187 | 1.58× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 102 | 77 | 1.32× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 461 | 135 | 3.40× | 0.35 → 0.35 |
| `html_escape` | 4 | 790 | 593 | 1.33× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 248 | 149 | 1.66× | 0.02 → 0.02 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2549.23 | 2538.27 |
| `/` | 16.09 | 15.87 |
| `/login` | 11.84 | 11.57 |
| `/projects` | 41.20 | 41.16 |
| `/issues` | 58.95 | 57.76 |
| `/issues/1` | 77.63 | 74.66 |
| `/projects/ecookbook` | 33.12 | 32.62 |
| **Six-page round** | **241.30** | **242.46** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. There was no overall page speedup in this run. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

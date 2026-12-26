# Running Redmine with blood-ruby

Measured on 2026-12-26 UTC with blood-ruby [`4b1f540`](https://github.com/Spaceghost/blood-ruby/commit/4b1f5407f647d832f416dda434a127b5d2758f78) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **Redmine, stock** stopped at `<internal:thread>:360: deadlock; recursive locking (ThreadError)`.
- **Redmine, map adapter** stopped at `<internal:bundler.rb>:37: Cannot load roadie-rails: cannot load such file -- nokogiri/nokogiri (Bundler::GemRequireError)`.
- **Concurrent::Map, map adapter** returned the reference output.
- **Rouge Ruby to HTML** returned the reference output.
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

A [separate install test](../tools/rails/vm-adapter.rb) matched all **125 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
23 methods, with the adapter enabled, and again after disabling it.
The test also checks Unicode truncation, indentation, custom inflections, CGI form encoding and an ERB template.

The [YAML comparison](../tools/rails/locales.rb) loads all **50 Redmine locale files** on each engine. It checks the order and nesting of 71,463 keys and the types and bytes of 71,223 scalar values. The two outputs match byte for byte.

The [decimal comparison](../tools/rails/decimal.rb) uses the bundle's **BigDecimal 4.1.4** and ActiveSupport conversions. Blood Ruby matched CRuby using both the shared bundle and a fresh local installation. The engines produced identical bytes for 11 rows covering prices, rounding, coercion, special values, quotient types, formatting, powers and square roots.

A syntax check compiles the file without loading its dependencies. Each denominator counts
files accepted by CRuby `-c`. The Redmine generator template containing ERB tags fails
that check and is excluded. The installed gem libraries include Active Support and
Railties, so their rows overlap.

| Corpus | Compiled by blood-ruby | Excluded by CRuby |
|---|---:|---:|
| Redmine | 348 / 348 | 1 |
| Active Support | 281 / 281 | 0 |
| Railties | 151 / 151 | 0 |
| Installed gem libraries | 6236 / 6236 | 0 |

Both interpreters run [the same workloads](../tools/rails/workload.rb) against the original
Redmine and ActiveSupport source files. The driver compares their answers before accepting
timings. CRuby runs with RubyGems disabled and no JIT. These are individual library calls.

| Workload | CRuby fresh ms | blood-ruby fresh ms | CRuby warm µs | blood-ruby warm µs |
|---|---:|---:|---:|---:|
| permissions | 11.434 | 4.243 | 3.784 | 11.358 |
| diff | 11.762 | 3.831 | 15.511 | 57.833 |
| text | 11.360 | 3.646 | 11.787 | 14.902 |
| grouping | 11.174 | 3.609 | 4.304 | 6.121 |
| concern | 10.983 | 3.310 | 0.753 | 2.233 |
| inflector | 23.715 | 20.564 | 52.037 | 288.982 |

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
| text | 3.646 | 22.439 | 14.902 | 2.833 | 5.26× |
| inflector | 20.564 | 24.371 | 288.982 | 141.225 | 2.05× |

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 404,626 comparisons against the original methods.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,
encodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3329 | 1063 | 3.13× | 7.64 → 2.00 |
| `camelize` | 139 | 2282 | 1083 | 2.11× | 6.60 → 2.00 |
| `humanize` | 72 | 5011 | 1072 | 4.67× | 13.83 → 2.00 |
| `pluralize` | 353 | 14394 | 2326 | 6.19× | 7.20 → 3.00 |
| `singularize` | 326 | 17258 | 2502 | 6.90× | 7.12 → 3.00 |
| `blank?` | 6822 | 195 | 106 | 1.84× | 0.00 → 0.00 |
| `present?` | 2078 | 229 | 143 | 1.60× | 0.00 → 0.00 |
| `presence` | 85 | 295 | 200 | 1.48× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 99 | 79 | 1.26× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 443 | 133 | 3.33× | 0.35 → 0.35 |
| `html_escape` | 4 | 784 | 583 | 1.34× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 235 | 148 | 1.59× | 0.02 → 0.02 |

## End-to-end requests on CRuby

Each process loads the unmodified app and warms all six routes. We alternate stock and
adapter order across four pairs of processes. Each pair uses the same seven seeded
shuffles. All responses passed status, page title and HTML tag sequence checks.
The check allows dynamic form tokens, cookies and timestamps to differ.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2535.06 | 2531.15 |
| `/` | 15.85 | 16.80 |
| `/login` | 11.90 | 12.29 |
| `/projects` | 40.98 | 43.18 |
| `/issues` | 58.66 | 60.27 |
| `/issues/1` | 76.35 | 79.01 |
| `/projects/ecookbook` | 32.62 | 33.73 |
| **Six-page round** | **245.17** | **249.71** |

Each path has 28 timed observations per configuration. The final row takes the median of
the 28 round totals. There was no overall page speedup in this run. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

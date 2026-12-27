# Running Redmine with blood-ruby

Measured on 2026-12-27 UTC with blood-ruby [`9111567`](https://github.com/Spaceghost/blood-ruby/commit/91115674516111031b08c1194d9325c7c090fbea) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **Redmine, stock** stopped at `<internal:thread>:378: deadlock; recursive locking (ThreadError)`.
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

A [separate install test](../tools/rails/vm-adapter.rb) matched all **185 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
30 methods, with the adapter enabled, and again after disabling it.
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
| permissions | 12.197 | 4.617 | 3.899 | 12.087 |
| diff | 12.149 | 4.273 | 15.601 | 59.894 |
| text | 11.946 | 4.270 | 12.068 | 15.818 |
| keys | 12.093 | 4.276 | 16.489 | 54.690 |
| grouping | 10.971 | 3.689 | 4.301 | 6.769 |
| concern | 11.135 | 3.668 | 0.763 | 2.383 |
| inflector | 23.782 | 21.711 | 52.170 | 308.054 |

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
| text | 4.270 | 29.732 | 15.818 | 3.188 | 4.96× |
| keys | 4.276 | 30.897 | 54.690 | 11.012 | 4.97× |
| inflector | 21.711 | 31.060 | 308.054 | 155.398 | 1.98× |

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 404,634 comparisons against the original methods.
[Key checks](../tools/test-deep-keys.rb) · 2132 key comparisons passed, plus identity, selection and override checks.
[Copy checks](../tools/test-deep-dup.rb) · Hash deep_dup matches defaults, identity, key order, mutable copies, GC, hooks and restoration.
[Query checks](../tools/test-query.rb) · 1040 query comparisons passed, plus dispatch, GC, selection and custom escaping.
[Transliteration](../tools/test-transliteration.rb) · 41464 of 69812 direct inputs accelerated, all matched the host.
932 Rails and I18n samples matched in four installation states.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,
encodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3319 | 1071 | 3.10× | 7.64 → 2.00 |
| `camelize` | 139 | 2310 | 1063 | 2.17× | 6.60 → 2.00 |
| `humanize` | 72 | 5040 | 1061 | 4.75× | 13.83 → 2.00 |
| `pluralize` | 353 | 14355 | 2375 | 6.04× | 7.20 → 3.00 |
| `singularize` | 326 | 16852 | 2422 | 6.96× | 7.12 → 3.00 |
| `blank?` | 6822 | 193 | 105 | 1.85× | 0.00 → 0.00 |
| `present?` | 2078 | 234 | 142 | 1.64× | 0.00 → 0.00 |
| `presence` | 85 | 293 | 188 | 1.56× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 101 | 80 | 1.26× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 452 | 125 | 3.61× | 0.35 → 0.35 |
| `html_escape` | 4 | 772 | 599 | 1.29× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 247 | 151 | 1.64× | 0.02 → 0.02 |

## End-to-end requests on CRuby

Each of 48 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 2678.93 | 250.10 | 244.64, 247.60, 245.54, 254.42, 252.47, 255.57, 248.20, 242.92, 284.77, 250.15, 246.42, 242.90 | 51 |
| Adapter without YAML | 2678.92 | 248.29 | 243.96, 241.24, 257.03, 258.75, 248.17, 249.61, 248.40, 235.02, 237.96, 255.86, 245.07, 245.21 | 51 |
| YAML only | 2695.92 | 213.25 | 208.13, 220.63, 204.90, 249.40, 204.39, 207.53, 204.98, 200.17, 224.51, 205.75, 209.23, 208.42 | 0 |
| Full adapter | 2669.37 | 208.19 | 198.70, 203.37, 217.28, 213.26, 210.86, 202.00, 199.98, 206.29, 211.38, 208.12, 204.82, 204.35 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-27T05:13:48+00:00 | 246.72 | 256.01 | 218.89 | 211.92 | -14.1% |
| 2026-12-27T05:15:58+00:00 | 250.36 | 248.29 | 204.69 | 205.27 | -18.0% |
| 2026-12-27T05:18:06+00:00 | 253.39 | 245.14 | 214.78 | 208.19 | -17.8% |

The StringIO column comes from an extra untimed round per process. Active Record
made **51 YAML writes** per round. All streams matched on
bytes, encoding and frozen state. The text configuration uses the defaults with
`yaml` disabled. The YAML-only configuration changes just the last stream write
in Psych 5.2.2. It skips a redundant `require "stringio"` per dump.
It uses Psych's original emitter and leaves class permissions, aliases and
loading alone. Other Psych versions keep their own writer. The cost of the
extra lookup depends on the host, bundle and filesystem.

[Standalone YAML checks](../tools/test-yaml-emitter.rb) · 813 YAML comparisons passed (Psych 5.2.2, stream optimization on).

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | 2678.93 | 2669.37 |
| `/` | 16.73 | 12.07 |
| `/login` | 12.77 | 8.00 |
| `/projects` | 42.87 | 34.70 |
| `/issues` | 59.80 | 52.02 |
| `/issues/1` | 78.54 | 64.60 |
| `/projects/ecookbook` | 33.93 | 29.00 |
| **Six-page round** | **250.10** | **208.19** |

Each path has 84 timed observations per configuration. The final row takes the median of
the 84 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

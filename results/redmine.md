# Running Redmine with blood-ruby

Measured on 2026-12-27 UTC with blood-ruby [`bf0c3b4`](https://github.com/Spaceghost/blood-ruby/commit/bf0c3b454f8df9ddce6bd9bacd9c7e6d66d1ff08) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **Redmine, stock** stopped at `<internal:thread>:368: deadlock; recursive locking (ThreadError)`.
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

A [separate install test](../tools/rails/vm-adapter.rb) matched all **140 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
25 methods, with the adapter enabled, and again after disabling it.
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
| permissions | 11.654 | 4.608 | 3.858 | 11.803 |
| diff | 14.013 | 4.537 | 16.930 | 60.146 |
| text | 11.639 | 3.889 | 11.271 | 15.288 |
| keys | 11.155 | 3.761 | 17.087 | 53.868 |
| grouping | 11.122 | 3.383 | 4.435 | 6.618 |
| concern | 11.626 | 4.010 | 0.768 | 2.324 |
| inflector | 22.998 | 20.459 | 50.846 | 300.889 |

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
| text | 3.889 | 23.249 | 15.288 | 2.885 | 5.30× |
| keys | 3.761 | 23.891 | 53.868 | 9.650 | 5.58× |
| inflector | 20.459 | 24.980 | 300.889 | 150.780 | 2.00× |

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **1,051 tests and 4,167 assertions**
with zero failures, zero errors and 3 identical skips. The adapter
also passed 404,634 comparisons against the original methods.
[Standalone nested key checks](../tools/test-deep-keys.rb) · 1066 nested key comparisons passed, plus identity, selection and override checks.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,
encodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3424 | 1120 | 3.06× | 7.64 → 2.00 |
| `camelize` | 139 | 3150 | 1107 | 2.85× | 6.60 → 2.00 |
| `humanize` | 72 | 7049 | 1084 | 6.51× | 13.83 → 2.00 |
| `pluralize` | 353 | 14958 | 2444 | 6.12× | 7.20 → 3.00 |
| `singularize` | 326 | 16955 | 2532 | 6.70× | 7.12 → 3.00 |
| `blank?` | 6822 | 194 | 109 | 1.77× | 0.00 → 0.00 |
| `present?` | 2078 | 231 | 152 | 1.52× | 0.00 → 0.00 |
| `presence` | 85 | 289 | 201 | 1.44× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 102 | 84 | 1.21× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 442 | 135 | 3.28× | 0.35 → 0.35 |
| `html_escape` | 4 | 781 | 699 | 1.12× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 254 | 145 | 1.75× | 0.02 → 0.02 |

## End-to-end requests on CRuby

Each of 48 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 3058.81 | 287.74 | 259.70, 283.94, 259.53, 298.63, 271.62, 327.26, 292.18, 324.42, 263.00, 414.54, 346.29, 304.94 | 51 |
| Adapter without YAML | 2947.85 | 326.11 | 255.27, 332.16, 280.52, 463.08, 264.33, 323.97, 281.20, 389.26, 349.93, 348.39, 336.33, 391.48 | 51 |
| YAML only | 2991.75 | 274.23 | 231.34, 242.53, 268.88, 632.48, 523.21, 344.82, 246.07, 267.08, 393.40, 323.78, 223.31, 250.29 | 0 |
| Full adapter | 2855.51 | 251.84 | 237.38, 217.72, 246.43, 209.69, 313.58, 269.41, 220.03, 261.45, 289.79, 301.46, 238.41, 236.88 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-27T01:27:36+00:00 | 275.15 | 301.46 | 262.85 | 229.82 | -16.5% |
| 2026-12-27T01:30:42+00:00 | 295.26 | 302.74 | 294.18 | 261.93 | -11.3% |
| 2026-12-27T01:33:31+00:00 | 309.04 | 349.16 | 266.39 | 266.12 | -13.9% |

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
| Boot | 3058.81 | 2855.51 |
| `/` | 18.17 | 13.58 |
| `/login` | 13.86 | 9.04 |
| `/projects` | 49.61 | 42.99 |
| `/issues` | 68.92 | 62.84 |
| `/issues/1` | 93.05 | 79.04 |
| `/projects/ecookbook` | 40.10 | 33.94 |
| **Six-page round** | **287.74** | **251.84** |

Each path has 84 timed observations per configuration. The final row takes the median of
the 84 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

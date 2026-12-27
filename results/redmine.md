# Running Redmine with blood-ruby

Measured on 2026-12-27 UTC with blood-ruby [`91bb783`](https://github.com/Spaceghost/blood-ruby/commit/91bb7837150581f23073701ddb89fe250f0df982) on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

## Direct interpreter

- **ActiveSupport, all core extensions** returned the reference output.
- **Rails with the map adapter** returned the reference output.
- **Redmine, stock** stopped at `<internal:thread>:337: deadlock; recursive locking (ThreadError)`.
- **Redmine, map adapter** stopped at `<internal:bundler.rb>:37: Cannot load roadie-rails: cannot load such file -- nokogiri/nokogiri (Bundler::GemRequireError)`.
- **Concurrent::Map, map adapter** returned the reference output.
- **Rouge Ruby to HTML** returned the reference output.
- **ActiveSupport::Gzip** returned the reference output.
- **ActiveSupport::Inflector** returned the reference output.

The [ActiveSupport check](../tools/rails/support.rb) requires `active_support/all` directly.
It checks nested hashes, date arithmetic, escaping and JSON conversion.
The [Rails check](../tools/rails/stack.rb) preloads RubyGems, Monitor and the map adapter.
It validates a model, caches a value, observes a notification, converts dates across
daylight saving time, parses a nested query and casts values with Active Record.

The second Redmine boot explicitly loads `blood_ruby/concurrent_map` after the application's
boot file. It moves the default callback outside concurrent-ruby's non-reentrant lock.
The separate map check covers stored false and nil values, a missing key and a repeated
lookup. The gzip check runs Rails' wrapper on 11,000 bytes including UTF-8 and NUL,
then checks the encodings, length and full decompressed content on both engines.

Blood Ruby matched CRuby on **3,328 results in each mode**.
The [comparison script](../tools/rails/inflections.rb) calls 13 Rails inflector operations on
256 model paths, fixture table names and class-name forms.
Both VMs ran unmodified Rails first. Blood Ruby repeated the checks with the two installed
gems enabled. The inflector timing below combines four naming calls per iteration.

A [separate install test](../tools/rails/vm-adapter.rb) matched all **194 observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
31 methods, with the adapter enabled, and again after disabling it.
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
| permissions | 16.254 | 8.135 | 4.413 | 8.452 |
| diff | 14.329 | 5.366 | 17.408 | 42.365 |
| text | 19.042 | 7.638 | 14.548 | 15.985 |
| keys | 13.955 | 5.092 | 19.580 | 31.870 |
| grouping | 14.099 | 4.520 | 5.278 | 6.078 |
| concern | 12.747 | 4.099 | 0.786 | 1.863 |
| inflector | 27.750 | 23.305 | 62.916 | 138.046 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first run and report the median of nine subsequent runs in alternating order.
Warm times are medians of 36 samples from four processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

### One Rails JSON request

A fresh Rack environment goes through [ActionController::Metal](../tools/rails/controller.rb).
The controller reads a nested query and returns HTTP 200 with `{"id":42,"status":"open"}`.
Each timed call checks the status, content type and response body. CRuby took
**106.42 µs** per request and Blood Ruby took **406.81 µs**.
Main-thread CPU time was 110.77 µs per request on CRuby and 381.58 µs on Blood Ruby. Blood Ruby preloads RubyGems, Monitor and its concurrent map adapter. Neither runtime uses
the ActiveSupport accelerator. This endpoint has no templates, database or Redmine boot.

Each runtime starts four times, alternating which runs first in each pair. Each process
warms up for 16 requests, then times 9 groups of
128. The table for 0.11 below covers only tasks that run on both versions.

### Change from the previous interpreter

Each task also ran on `blood-ruby 0.11.0 (Blood Ruby interpreter)` using the same Ruby files and CPU.
Both standalone VMs returned the same answers as CRuby. Negative changes mean less time per call.

| Task | Previous µs | Current µs | Time change |
|---|---:|---:|---:|
| permissions | 13.476 | 8.452 | -37.3% |
| diff | 76.388 | 42.365 | -44.5% |
| text | 17.320 | 15.985 | -7.7% |
| keys | 65.287 | 31.870 | -51.2% |
| grouping | 7.212 | 6.078 | -15.7% |
| concern | 2.569 | 1.863 | -27.5% |
| inflector | 352.186 | 138.046 | -60.8% |

### CPU time after warmup

Median main-thread CPU microseconds per call. One pair of reads from the
[Linux scheduler counter](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat)
spans all nine loops in each of four processes. This includes the small
loop and checking overhead between samples. Reading once per process
reduces the impact of scheduler accounting intervals. The elapsed times
above use the monotonic clock around each loop and include scheduling delays.

| Task | CRuby | Previous VM | Blood Ruby | VM + adapter |
|---|---:|---:|---:|---:|
| permissions | 3.966 | 11.931 | 7.611 | — |
| diff | 15.881 | 61.239 | 35.937 | — |
| text | 12.125 | 15.576 | 14.327 | 2.664 |
| keys | 16.562 | 55.892 | 28.700 | 8.043 |
| grouping | 4.453 | 6.844 | 5.828 | — |
| concern | 0.774 | 2.403 | 1.769 | — |
| inflector | 53.755 | 324.181 | 131.502 | 66.221 |

### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
| text | 7.638 | 36.955 | 15.985 | 2.979 | 5.37× |
| keys | 5.092 | 35.104 | 31.870 | 9.006 | 3.54× |
| inflector | 23.305 | 34.040 | 138.046 | 68.456 | 2.02× |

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
[Interpolation](../tools/test-interpolation.rb) · 1269 I18n interpolation samples matched in four installation states.
[Action View](../tools/test-action-view.rb) · 5112 Action View attribute cases matched in three installation states.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,
encodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
| `underscore` | 855 | 3745 | 1035 | 3.62× | 7.64 → 2.00 |
| `camelize` | 139 | 2723 | 1082 | 2.52× | 6.60 → 2.00 |
| `humanize` | 72 | 5736 | 1033 | 5.55× | 13.83 → 2.00 |
| `pluralize` | 353 | 15064 | 2359 | 6.39× | 7.20 → 3.00 |
| `singularize` | 326 | 17292 | 2629 | 6.58× | 7.12 → 3.00 |
| `blank?` | 6822 | 198 | 103 | 1.92× | 0.00 → 0.00 |
| `present?` | 2078 | 230 | 143 | 1.61× | 0.00 → 0.00 |
| `presence` | 85 | 298 | 190 | 1.57× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 99 | 79 | 1.27× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 530 | 134 | 3.96× | 0.35 → 0.35 |
| `html_escape` | 4 | 773 | 622 | 1.24× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 240 | 149 | 1.61× | 0.02 → 0.02 |

### Action View attribute rendering

[Replaying the same options](../tools/rails/tag_replay.rb) across six routes produced **1,082** results identical to the original Rails render. The Blood implementation handled **922** of them. Rails handled the rest, including any attribute requiring escaping.

The replay retains the original objects in memory. It checks output bytes, encoding, class, mutability and HTML safety before and after each sample. Each selection runs once in all six possible orders in one process. Medians cover at least 20,000 calls per sample.

| Selection | ns/call | Objects/call | Speedup |
|---|---:|---:|---:|
| Rails | 4173 | 4.04 | 1.00× |
| Only `tag_options` | 2198 | 2.15 | 1.90× |
| Full adapter | 1585 | 2.15 | 2.63× |

## End-to-end requests on CRuby

Each of 48 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 3051.12 | 293.33 | 282.16, 310.63, 272.68, 266.71, 292.40, 322.85, 273.97, 284.28, 260.06, 309.62, 408.34, 331.35 | 51 |
| Adapter without YAML | 2999.09 | 296.34 | 258.97, 271.51, 287.13, 299.06, 325.66, 346.08, 280.21, 272.43, 296.71, 280.89, 338.57, 342.82 | 51 |
| YAML only | 2987.73 | 249.36 | 240.39, 252.54, 222.17, 220.45, 274.53, 257.86, 293.54, 251.23, 243.30, 226.21, 268.11, 326.51 | 0 |
| Full adapter | 3122.69 | 233.12 | 214.56, 219.63, 210.27, 214.09, 211.69, 258.84, 262.29, 243.90, 228.05, 274.19, 259.79, 284.83 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-27T10:28:25+00:00 | 274.83 | 273.06 | 233.89 | 214.49 | -22.0% |
| 2026-12-27T10:31:02+00:00 | 292.79 | 295.39 | 266.67 | 250.10 | -14.6% |
| 2026-12-27T10:37:03+00:00 | 322.96 | 306.62 | 255.53 | 261.78 | -18.9% |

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
| Boot | 3051.12 | 3122.69 |
| `/` | 19.03 | 13.14 |
| `/login` | 14.61 | 8.63 |
| `/projects` | 51.29 | 40.22 |
| `/issues` | 69.10 | 60.33 |
| `/issues/1` | 94.77 | 74.65 |
| `/projects/ecookbook` | 39.22 | 32.72 |
| **Six-page round** | **293.33** | **233.12** |

Each path has 84 timed observations per configuration. The final row takes the median of
the 84 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

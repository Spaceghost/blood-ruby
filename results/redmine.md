# Running Redmine with blood-ruby

Measured on 2026-12-28 UTC on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
The standalone interpreter was built from [`74a432f`](https://github.com/Spaceghost/blood-ruby/commit/74a432f0bb1c2fb82be05328fbbb076071fd8ea2). The ActiveSupport adapter was installed separately.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

<details>
<summary>Verify the interpreter, gems and Redmine bundle with SHA-256</summary>

```text
81b223ef1a5adffc2a0277ed8960620344dbe1572c9b0843e8f0544d381a2f9b  bin/blood-ruby
691f6411c646d5fc5d0ab656935afae325aac90d95fa8bcb4120d514aa2e3296  blood-ruby-inflector-0.13.0.gem
b1230019e32f15dc1cb359c38b0b28a7e3160d73af7abfa81f34ec9a6f215569  blood-ruby-activesupport-0.13.0.gem
cdd57c88d0b3a1c05e733529de1ef4d9af0cb3e1e5dade434c8d5dd80878789e  tools/rails/Redmine.lock
```

</details>

## Direct interpreter

- **ActiveSupport, all core extensions** returned the reference output.
- **Rails** returned the reference output.
- **Redmine without native adapters** stopped at `<internal:bundler.rb>:37: Cannot load roadie-rails: cannot load such file -- nokogiri/nokogiri (Bundler::GemRequireError)`.
- **Redmine without native adapters or the map fix** stopped at `<internal:thread>:433: deadlock; recursive locking (ThreadError)`.
- **Concurrent::Map, map adapter** returned the reference output.
- **Rouge Ruby to HTML** returned the reference output.
- **ActiveSupport::Gzip** returned the reference output.
- **ActiveSupport::Inflector** returned the reference output.

The load checks above run without the optional native adapters. For complete
requests with the adapters and the unmodified app tests, see the [six Redmine
pages](pages.md) and [controller and model test results](redmine-vm.json).
The small endpoints below isolate specific parts of Rails.

The [ActiveSupport check](../tools/rails/support.rb) requires `active_support/all` directly.
It checks nested hashes, date arithmetic, escaping and JSON conversion.
The [Rails check](../tools/rails/stack.rb) requires Rails directly.
It validates a model, caches a value, observes a notification, converts dates across
daylight saving time, parses a nested query and casts values with Active Record.

The default run applies the synchronized read fix for concurrent-ruby 1.3.8. The second Redmine boot disables it with `BLOOD_RUBY_CONCURRENT_MAP=0`.
The fix moves the default callback outside concurrent-ruby's non-reentrant lock.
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
| permissions | 15.129 | 5.377 | 4.382 | 5.321 |
| diff | 14.844 | 5.883 | 16.057 | 37.073 |
| text | 12.267 | 4.629 | 12.193 | 14.313 |
| keys | 12.188 | 4.628 | 16.587 | 28.263 |
| grouping | 12.227 | 4.349 | 4.544 | 3.978 |
| concern | 16.367 | 7.373 | 0.879 | 1.839 |
| inflector | 26.123 | 22.047 | 57.476 | 133.276 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first run and report the median of nine subsequent runs in alternating order.
Warm times are medians of 36 samples from four processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

### One Rails JSON request

A fresh Rack environment goes through [ActionController::Metal](../tools/rails/controller.rb).
The controller reads a nested query and returns HTTP 200 with `{"id":42,"status":"open"}`.
Each timed call checks the status, content type and response body. CRuby took
**111.71 µs** per request and Blood Ruby took **306.70 µs**.
Main-thread CPU time was 112.08 µs per request on CRuby and 294.90 µs on Blood Ruby. Blood Ruby requires Rails directly. RubyGems loads on demand and the synchronized map fix activates with concurrent-ruby 1.3.8. The ActiveSupport accelerator stays off in every process.
This endpoint has no templates, database or Redmine boot.

The same request took **440.21 µs** in `blood-ruby 0.12.0 (Blood Ruby interpreter)` (-30.3% change in the current build). Its CPU time was 388.49 µs. The previous build preloaded RubyGems, Monitor and the map adapter before warmup.

Each runtime starts 6 times, using each possible process order once. Each process
warms up for 16 requests, then times 9 groups of
128.

### Four open issues from SQLite

The [read-only endpoint](../tools/rails/open_issues.rb) parses a project filter,
joins issues to statuses and projects with Active Record, then encodes four
Redmine fixture rows as JSON. Both engines returned HTTP 200 and identical
response bytes. It uses local models without booting the whole app or loading
the ActiveSupport accelerator.

| Time per warm request | CRuby | Blood Ruby | Blood Ruby / CRuby |
|---|---:|---:|---:|
| Wall (µs) | 956.19 | 2201.11 | 2.30× |
| CPU (µs) | 881.15 | 2074.00 | 2.35× |

Each runtime ran in four processes. After 16 warmup requests,
each process timed 9 groups of 32 requests.
Wall time uses the median group. CPU time uses the median of the main-thread
totals divided by the timed request count. Both used sqlite3 2.5.0, linked to
SQLite 3.47.2 on CRuby and 3.40.1
on Blood Ruby. The separate database checks also matched for bindings, schema
changes, transactions and association writes.

### Change from the previous interpreter

Each task also ran on `blood-ruby 0.12.0 (Blood Ruby interpreter)` using the same Ruby files and CPU.
Both standalone VMs returned the same answers as CRuby. Negative changes mean less time per call.

| Task | Previous µs | Current µs | Time change |
|---|---:|---:|---:|
| permissions | 8.731 | 5.321 | -39.1% |
| diff | 36.389 | 37.073 | +1.9% |
| text | 14.619 | 14.313 | -2.1% |
| keys | 29.712 | 28.263 | -4.9% |
| grouping | 5.977 | 3.978 | -33.4% |
| concern | 1.915 | 1.839 | -4.0% |
| inflector | 147.189 | 133.276 | -9.5% |

### CPU time after warmup

Median main-thread CPU microseconds per call. One pair of reads from the
[Linux scheduler counter](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat)
spans all nine loops in each of four processes. This includes the small
loop and checking overhead between samples. Reading once per process
reduces the impact of scheduler accounting intervals. The elapsed times
above use the monotonic clock around each loop and include scheduling delays.

| Task | CRuby | Previous VM | Blood Ruby | VM + adapter |
|---|---:|---:|---:|---:|
| permissions | 3.971 | 7.711 | 4.822 | — |
| diff | 15.973 | 35.888 | 36.175 | — |
| text | 12.059 | 14.385 | 14.133 | 1.451 |
| keys | 16.523 | 29.095 | 28.036 | 6.537 |
| grouping | 4.468 | 5.898 | 3.919 | — |
| concern | 0.775 | 1.754 | 1.688 | — |
| inflector | 53.413 | 133.571 | 120.725 | 48.443 |

### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
| text | 4.629 | 29.000 | 14.313 | 1.473 | 9.72× |
| keys | 4.628 | 29.380 | 28.263 | 6.649 | 4.25× |
| inflector | 22.047 | 32.078 | 133.276 | 57.373 | 2.32× |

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
| `underscore` | 855 | 3971 | 1518 | 2.62× | 7.64 → 2.00 |
| `camelize` | 139 | 2640 | 2330 | 1.13× | 6.60 → 2.00 |
| `humanize` | 72 | 6308 | 2248 | 2.81× | 13.83 → 2.00 |
| `pluralize` | 353 | 17400 | 3757 | 4.63× | 7.20 → 3.00 |
| `singularize` | 326 | 19680 | 2997 | 6.57× | 7.12 → 3.00 |
| `blank?` | 6822 | 211 | 105 | 2.01× | 0.00 → 0.00 |
| `present?` | 2078 | 240 | 146 | 1.64× | 0.00 → 0.00 |
| `presence` | 85 | 306 | 200 | 1.53× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 104 | 81 | 1.29× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 461 | 170 | 2.72× | 0.35 → 0.35 |
| `html_escape` | 4 | 806 | 1068 | 0.75× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 254 | 451 | 0.56× | 0.02 → 0.02 |

### Action View attribute rendering

[Replaying the same options](../tools/rails/tag_replay.rb) across six routes produced **1,082** results identical to the original Rails render. The Blood implementation handled **922** of them. Rails handled the rest, including any attribute requiring escaping.

The replay retains the original objects in memory. It checks output bytes, encoding, class, mutability and HTML safety before and after each sample. Each selection runs once in all six possible orders in one process. Medians cover at least 20,000 calls per sample.

| Selection | ns/call | Objects/call | Speedup |
|---|---:|---:|---:|
| Rails | 4921 | 4.04 | 1.00× |
| Only `tag_options` | 2643 | 2.15 | 1.86× |
| Full adapter | 2228 | 2.15 | 2.21× |

## End-to-end requests on CRuby

Each of 64 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 3991.24 | 360.73 | 428.99, 356.71, 404.79, 376.15, 323.71, 305.30, 358.67, 345.08, 355.28, 336.18, 602.47, 711.90, 349.99, 444.81, 301.30, 302.34 | 51 |
| Adapter without YAML | 3834.52 | 352.06 | 328.39, 297.41, 364.07, 314.36, 308.65, 303.13, 417.11, 328.89, 339.61, 473.44, 380.02, 364.25, 389.50, 326.20, 402.46, 484.61 | 51 |
| YAML only | 3936.88 | 300.68 | 307.53, 315.81, 257.85, 253.06, 256.64, 311.73, 466.86, 310.57, 296.66, 589.96, 537.74, 282.78, 254.90, 316.87, 332.18, 317.96 | 0 |
| Full adapter | 3614.72 | 314.15 | 577.92, 273.83, 269.41, 285.41, 256.78, 314.94, 271.52, 350.41, 310.17, 418.06, 623.23, 600.46, 308.95, 418.11, 390.92, 249.47 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-28T00:40:09+00:00 | 381.47 | 329.90 | 276.08 | 284.83 | -25.3% |
| 2026-12-28T00:45:39+00:00 | 336.32 | 319.25 | 302.86 | 281.36 | -16.3% |
| 2026-12-28T00:50:01+00:00 | 430.19 | 373.33 | 407.18 | 496.00 | +15.3% |
| 2026-12-28T00:53:50+00:00 | 327.45 | 389.20 | 306.01 | 310.95 | -5.0% |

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
| Boot | 3991.24 | 3614.72 |
| `/` | 23.54 | 16.48 |
| `/login` | 17.17 | 10.91 |
| `/projects` | 62.67 | 54.32 |
| `/issues` | 86.47 | 82.87 |
| `/issues/1` | 114.40 | 101.04 |
| `/projects/ecookbook` | 48.06 | 41.88 |
| **Six-page round** | **360.73** | **314.15** |

Each path has 112 timed observations per configuration. The final row takes the median of
the 112 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

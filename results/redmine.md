# Running Redmine with blood-ruby

Measured on 2026-12-28 UTC on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
The standalone interpreter was built from [`cff88dd`](https://github.com/Spaceghost/blood-ruby/commit/cff88dd6264a68fb74ad79f18dbc5920a35e45b6). The ActiveSupport adapter was installed separately.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

<details>
<summary>Verify the interpreter, gems and Redmine bundle with SHA-256</summary>

```text
ec2cfe8e197e26a7b622e10162fdad8586a7a16004edb71817171158cad55277  bin/blood-ruby
930796b7b0c245b982de1beb86bdcc356c2986fd8be58d4fd81f65f56f9cab8e  blood-ruby-inflector-0.14.0.gem
5b7a83e0438eca622831190b48a8fcd513600269bb39de22f11d5209cfcef067  blood-ruby-activesupport-0.14.0.gem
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
| permissions | 18.046 | 6.991 | 3.904 | 4.989 |
| diff | 12.174 | 4.553 | 15.425 | 36.210 |
| text | 11.979 | 4.318 | 11.778 | 13.642 |
| keys | 11.487 | 4.011 | 17.875 | 29.675 |
| grouping | 17.973 | 5.628 | 6.444 | 5.293 |
| concern | 13.792 | 4.401 | 1.180 | 2.185 |
| inflector | 38.835 | 35.322 | 58.897 | 131.066 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first run and report the median of nine subsequent runs in alternating order.
Warm times are medians of 36 samples from four processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

### One Rails JSON request

A fresh Rack environment goes through [ActionController::Metal](../tools/rails/controller.rb).
The controller reads a nested query and returns HTTP 200 with `{"id":42,"status":"open"}`.
Each timed call checks the status, content type and response body. CRuby took
**127.94 µs** per request and Blood Ruby took **308.47 µs**.
Main-thread CPU time was 114.88 µs per request on CRuby and 281.23 µs on Blood Ruby. Blood Ruby requires Rails directly. RubyGems loads on demand and the synchronized map fix activates with concurrent-ruby 1.3.8. The ActiveSupport accelerator stays off in every process.
This endpoint has no templates, database or Redmine boot.

The same request took **354.80 µs** in `blood-ruby 0.13.0 (Blood Ruby interpreter)` (-13.1% change in the current build). Its CPU time was 300.74 µs.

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
| Wall (µs) | 1248.37 | 2703.63 | 2.17× |
| CPU (µs) | 1003.93 | 2103.67 | 2.10× |

Each runtime ran in four processes. After 16 warmup requests,
each process timed 9 groups of 32 requests.
Wall time uses the median group. CPU time uses the median of the main-thread
totals divided by the timed request count. Both used sqlite3 2.5.0, linked to
SQLite 3.47.2 on CRuby and 3.40.1
on Blood Ruby. The separate database checks also matched for bindings, schema
changes, transactions and association writes.

### Change from the previous interpreter

Each task also ran on `blood-ruby 0.13.0 (Blood Ruby interpreter)` using the same Ruby files and CPU.
Both standalone VMs returned the same answers as CRuby. Negative changes mean less time per call.

| Task | Previous µs | Current µs | Time change |
|---|---:|---:|---:|
| permissions | 4.813 | 4.989 | +3.6% |
| diff | 35.618 | 36.210 | +1.7% |
| text | 13.963 | 13.642 | -2.3% |
| keys | 28.653 | 29.675 | +3.6% |
| grouping | 5.544 | 5.293 | -4.5% |
| concern | 2.056 | 2.185 | +6.3% |
| inflector | 135.721 | 131.066 | -3.4% |

### CPU time after warmup

Median main-thread CPU microseconds per call. One pair of reads from the
[Linux scheduler counter](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat)
spans all nine loops in each of four processes. This includes the small
loop and checking overhead between samples. Reading once per process
reduces the impact of scheduler accounting intervals. The elapsed times
above use the monotonic clock around each loop and include scheduling delays.

| Task | CRuby | Previous VM | Blood Ruby | VM + adapter |
|---|---:|---:|---:|---:|
| permissions | 3.866 | 4.766 | 4.927 | — |
| diff | 15.502 | 35.433 | 36.008 | — |
| text | 11.746 | 13.912 | 13.555 | 1.437 |
| keys | 16.490 | 28.276 | 28.665 | 6.630 |
| grouping | 4.560 | 3.955 | 4.014 | — |
| concern | 0.794 | 1.735 | 1.752 | — |
| inflector | 53.931 | 119.962 | 113.563 | 44.637 |

### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
| text | 4.318 | 28.509 | 13.642 | 1.435 | 9.51× |
| keys | 4.011 | 28.133 | 29.675 | 6.947 | 4.27× |
| inflector | 35.322 | 44.135 | 131.066 | 54.692 | 2.40× |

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
| `underscore` | 855 | 4026 | 1189 | 3.39× | 7.64 → 2.00 |
| `camelize` | 139 | 2530 | 1188 | 2.13× | 6.60 → 2.00 |
| `humanize` | 72 | 5756 | 1124 | 5.12× | 13.83 → 2.00 |
| `pluralize` | 353 | 17775 | 2553 | 6.96× | 7.20 → 3.00 |
| `singularize` | 326 | 20445 | 2646 | 7.73× | 7.12 → 3.00 |
| `blank?` | 6822 | 223 | 127 | 1.75× | 0.00 → 0.00 |
| `present?` | 2078 | 257 | 167 | 1.54× | 0.00 → 0.00 |
| `presence` | 85 | 310 | 198 | 1.57× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 110 | 82 | 1.35× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 498 | 139 | 3.58× | 0.35 → 0.35 |
| `html_escape` | 4 | 882 | 726 | 1.22× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 271 | 175 | 1.55× | 0.02 → 0.02 |

### Action View attribute rendering

[Replaying the same options](../tools/rails/tag_replay.rb) across six routes produced **1,082** results identical to the original Rails render. The Blood implementation handled **922** of them. Rails handled the rest, including any attribute requiring escaping.

The replay retains the original objects in memory. It checks output bytes, encoding, class, mutability and HTML safety before and after each sample. Each selection runs once in all six possible orders in one process. Medians cover at least 20,000 calls per sample.

| Selection | ns/call | Objects/call | Speedup |
|---|---:|---:|---:|
| Rails | 5258 | 4.04 | 1.00× |
| Only `tag_options` | 2637 | 2.15 | 1.99× |
| Full adapter | 1879 | 2.15 | 2.80× |

## End-to-end requests on CRuby

Each of 64 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 2964.49 | 289.90 | 273.92, 259.82, 279.74, 350.28, 336.23, 298.67, 281.21, 313.55, 300.19, 245.36, 240.68, 245.77, 321.91, 360.79, 298.13, 303.01 | 51 |
| Adapter without YAML | 3085.43 | 292.83 | 281.18, 316.79, 303.68, 368.10, 337.23, 278.15, 281.84, 292.61, 240.24, 297.84, 232.00, 274.04, 295.30, 286.01, 317.03, 288.56 | 51 |
| YAML only | 3104.82 | 249.36 | 234.13, 244.42, 280.03, 268.12, 264.74, 245.04, 248.96, 254.22, 229.35, 245.33, 207.26, 223.83, 245.83, 395.14, 252.46, 290.86 | 0 |
| Full adapter | 3064.35 | 250.65 | 255.34, 258.62, 241.32, 259.50, 255.53, 258.13, 264.70, 257.64, 219.09, 213.10, 200.25, 192.14, 244.48, 307.35, 423.92, 294.49 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-28T03:54:46+00:00 | 279.55 | 306.22 | 261.39 | 254.39 | -9.0% |
| 2026-12-28T03:59:08+00:00 | 303.56 | 294.01 | 250.33 | 257.89 | -15.0% |
| 2026-12-28T04:04:41+00:00 | 257.71 | 255.85 | 228.97 | 212.74 | -17.5% |
| 2026-12-28T04:11:04+00:00 | 318.18 | 296.94 | 288.16 | 291.61 | -8.4% |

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
| Boot | 2964.49 | 3064.35 |
| `/` | 19.06 | 13.70 |
| `/login` | 14.56 | 9.17 |
| `/projects` | 50.21 | 44.18 |
| `/issues` | 69.35 | 61.98 |
| `/issues/1` | 90.58 | 78.97 |
| `/projects/ecookbook` | 39.22 | 33.72 |
| **Six-page round** | **289.90** | **250.65** |

Each path has 112 timed observations per configuration. The final row takes the median of
the 112 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

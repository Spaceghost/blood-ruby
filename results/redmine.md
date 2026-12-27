# Running Redmine with blood-ruby

Measured on 2026-12-27 UTC on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
The standalone interpreter was built from [`37b91e5`](https://github.com/Spaceghost/blood-ruby/commit/37b91e54d9980a7b096efa90520eedaa5580ee8d). The ActiveSupport adapter was installed separately.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

<details>
<summary>Verify the interpreter, gems and Redmine bundle with SHA-256</summary>

```text
cde651c6626c98e9ac0f9fa177046b92d711d52b775e26944dc2828a405139a5  bin/blood-ruby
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
| permissions | 14.853 | 5.160 | 4.096 | 5.278 |
| diff | 12.584 | 4.698 | 16.223 | 37.575 |
| text | 12.640 | 4.876 | 13.925 | 14.699 |
| keys | 12.407 | 5.171 | 21.651 | 32.848 |
| grouping | 12.349 | 4.233 | 5.420 | 4.090 |
| concern | 12.080 | 4.683 | 1.060 | 1.796 |
| inflector | 26.359 | 22.267 | 53.925 | 134.565 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first run and report the median of nine subsequent runs in alternating order.
Warm times are medians of 36 samples from four processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

### One Rails JSON request

A fresh Rack environment goes through [ActionController::Metal](../tools/rails/controller.rb).
The controller reads a nested query and returns HTTP 200 with `{"id":42,"status":"open"}`.
Each timed call checks the status, content type and response body. CRuby took
**104.38 µs** per request and Blood Ruby took **294.01 µs**.
Main-thread CPU time was 109.86 µs per request on CRuby and 291.25 µs on Blood Ruby. Blood Ruby requires Rails directly. RubyGems loads on demand and the synchronized map fix activates with concurrent-ruby 1.3.8. The ActiveSupport accelerator stays off in every process.
This endpoint has no templates, database or Redmine boot.

The same request took **389.64 µs** in `blood-ruby 0.12.0 (Blood Ruby interpreter)` (-24.5% change in the current build). Its CPU time was 381.71 µs. The previous build preloaded RubyGems, Monitor and the map adapter before warmup.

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
| Wall (µs) | 941.94 | 2288.12 | 2.43× |
| CPU (µs) | 867.80 | 2183.97 | 2.52× |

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
| permissions | 8.231 | 5.278 | -35.9% |
| diff | 37.442 | 37.575 | +0.4% |
| text | 16.896 | 14.699 | -13.0% |
| keys | 31.256 | 32.848 | +5.1% |
| grouping | 6.870 | 4.090 | -40.5% |
| concern | 2.068 | 1.796 | -13.1% |
| inflector | 137.674 | 134.565 | -2.3% |

### CPU time after warmup

Median main-thread CPU microseconds per call. One pair of reads from the
[Linux scheduler counter](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat)
spans all nine loops in each of four processes. This includes the small
loop and checking overhead between samples. Reading once per process
reduces the impact of scheduler accounting intervals. The elapsed times
above use the monotonic clock around each loop and include scheduling delays.

| Task | CRuby | Previous VM | Blood Ruby | VM + adapter |
|---|---:|---:|---:|---:|
| permissions | 3.939 | 7.545 | 4.842 | — |
| diff | 15.447 | 35.828 | 35.939 | — |
| text | 12.253 | 14.575 | 13.808 | 1.480 |
| keys | 16.703 | 29.170 | 28.368 | 6.600 |
| grouping | 4.468 | 5.897 | 3.854 | — |
| concern | 0.775 | 1.776 | 1.690 | — |
| inflector | 52.547 | 129.810 | 116.895 | 47.140 |

### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
| text | 4.876 | 29.922 | 14.699 | 1.836 | 8.01× |
| keys | 5.171 | 30.941 | 32.848 | 6.850 | 4.80× |
| inflector | 22.267 | 35.740 | 134.565 | 47.595 | 2.83× |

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
| `underscore` | 855 | 4148 | 1141 | 3.64× | 7.64 → 2.00 |
| `camelize` | 139 | 2547 | 1083 | 2.35× | 6.60 → 2.00 |
| `humanize` | 72 | 5815 | 1075 | 5.41× | 13.83 → 2.00 |
| `pluralize` | 353 | 17764 | 2520 | 7.05× | 7.20 → 3.00 |
| `singularize` | 326 | 20289 | 2654 | 7.64× | 7.12 → 3.00 |
| `blank?` | 6822 | 212 | 102 | 2.08× | 0.00 → 0.00 |
| `present?` | 2078 | 234 | 147 | 1.59× | 0.00 → 0.00 |
| `presence` | 85 | 310 | 189 | 1.64× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 101 | 79 | 1.27× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 559 | 138 | 4.04× | 0.35 → 0.35 |
| `html_escape` | 4 | 839 | 664 | 1.26× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 328 | 150 | 2.18× | 0.02 → 0.02 |

### Action View attribute rendering

[Replaying the same options](../tools/rails/tag_replay.rb) across six routes produced **1,082** results identical to the original Rails render. The Blood implementation handled **922** of them. Rails handled the rest, including any attribute requiring escaping.

The replay retains the original objects in memory. It checks output bytes, encoding, class, mutability and HTML safety before and after each sample. Each selection runs once in all six possible orders in one process. Medians cover at least 20,000 calls per sample.

| Selection | ns/call | Objects/call | Speedup |
|---|---:|---:|---:|
| Rails | 5147 | 4.04 | 1.00× |
| Only `tag_options` | 2516 | 2.15 | 2.05× |
| Full adapter | 1993 | 2.15 | 2.58× |

## End-to-end requests on CRuby

Each of 64 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 3227.10 | 331.58 | 418.79, 346.22, 327.96, 333.04, 320.84, 330.97, 335.67, 328.13, 320.49, 335.22, 331.46, 352.87, 329.35, 317.63, 315.92, 405.51 | 51 |
| Adapter without YAML | 3286.84 | 318.82 | 285.98, 324.18, 344.55, 346.04, 317.09, 320.81, 311.24, 329.87, 325.96, 364.62, 285.31, 284.60, 331.58, 314.81, 284.70, 323.49 | 51 |
| YAML only | 3380.19 | 269.44 | 296.57, 269.37, 291.95, 279.85, 289.17, 256.96, 268.34, 247.52, 292.99, 258.86, 262.49, 253.73, 248.08, 308.45, 268.85, 285.93 | 0 |
| Full adapter | 3277.58 | 272.78 | 354.93, 262.04, 319.64, 305.41, 295.54, 247.86, 260.55, 325.48, 232.19, 266.34, 279.98, 280.23, 256.73, 279.87, 232.54, 277.77 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-27T21:41:03+00:00 | 342.36 | 334.89 | 288.32 | 312.43 | -8.7% |
| 2026-12-27T21:44:48+00:00 | 326.57 | 318.95 | 261.17 | 286.11 | -12.4% |
| 2026-12-27T21:49:30+00:00 | 331.69 | 315.94 | 269.91 | 264.34 | -20.3% |
| 2026-12-27T21:51:27+00:00 | 332.26 | 314.45 | 269.94 | 258.82 | -22.1% |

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
| Boot | 3227.10 | 3277.58 |
| `/` | 20.78 | 14.47 |
| `/login` | 15.66 | 9.53 |
| `/projects` | 56.43 | 44.69 |
| `/issues` | 77.83 | 66.12 |
| `/issues/1` | 102.19 | 84.15 |
| `/projects/ecookbook` | 45.60 | 37.06 |
| **Six-page round** | **331.58** | **272.78** |

Each path has 112 timed observations per configuration. The final row takes the median of
the 112 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

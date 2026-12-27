# Running Redmine with blood-ruby

Measured on 2026-12-27 UTC on Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz, logical CPU 3.
The standalone interpreter was built from [`91bb783`](https://github.com/Spaceghost/blood-ruby/commit/91bb7837150581f23073701ddb89fe250f0df982). The ActiveSupport adapter was installed separately.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine 6.1.7.stable](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails 7.2.4 and SQLite 3.47.2. The reference is `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]`.
Tests use the app's own fixtures and run offline without a web server or external database.

<details>
<summary>Verify the interpreter, gems and Redmine bundle with SHA-256</summary>

```text
493efde031186551f8e00671469a472ee26dc01b48bef454390d394116e6ce2f  bin/blood-ruby
97e9ecf9dc09222ba20c9eecc01ed1b40a4bd803a3dd342b8718604fa2a05cc2  blood-ruby-inflector-0.12.0.gem
c43e3857ba7692380411c9918bae2f08ae25b6353e978deb361c5052c3c547ad  blood-ruby-activesupport-0.12.0.gem
cdd57c88d0b3a1c05e733529de1ef4d9af0cb3e1e5dade434c8d5dd80878789e  tools/rails/Redmine.lock
```

</details>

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
| permissions | 12.686 | 4.306 | 3.860 | 8.338 |
| diff | 12.518 | 4.736 | 15.199 | 35.187 |
| text | 14.440 | 5.017 | 12.865 | 16.402 |
| keys | 11.996 | 4.517 | 16.335 | 28.534 |
| grouping | 11.480 | 3.829 | 4.381 | 5.850 |
| concern | 11.828 | 4.046 | 0.763 | 1.770 |
| inflector | 25.754 | 21.837 | 53.845 | 131.023 |

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first run and report the median of nine subsequent runs in alternating order.
Warm times are medians of 36 samples from four processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

### One Rails JSON request

A fresh Rack environment goes through [ActionController::Metal](../tools/rails/controller.rb).
The controller reads a nested query and returns HTTP 200 with `{"id":42,"status":"open"}`.
Each timed call checks the status, content type and response body. CRuby took
**102.00 µs** per request and Blood Ruby took **376.02 µs**.
Main-thread CPU time was 109.81 µs per request on CRuby and 373.66 µs on Blood Ruby. Blood Ruby preloads RubyGems, Monitor and its concurrent map adapter. Neither runtime uses
the ActiveSupport accelerator. This endpoint has no templates, database or Redmine boot.

Each runtime starts four times, alternating which runs first in each pair. Each process
warms up for 16 requests, then times 9 groups of
128. The table for 0.11 below covers only tasks that run on both versions.

### Change from the previous interpreter

Each task also ran on `blood-ruby 0.11.0 (Blood Ruby interpreter)` using the same Ruby files and CPU.
Both standalone VMs returned the same answers as CRuby. Negative changes mean less time per call.

| Task | Previous µs | Current µs | Time change |
|---|---:|---:|---:|
| permissions | 11.928 | 8.338 | -30.1% |
| diff | 61.193 | 35.187 | -42.5% |
| text | 17.081 | 16.402 | -4.0% |
| keys | 59.012 | 28.534 | -51.6% |
| grouping | 6.890 | 5.850 | -15.1% |
| concern | 2.420 | 1.770 | -26.9% |
| inflector | 333.319 | 131.023 | -60.7% |

### CPU time after warmup

Median main-thread CPU microseconds per call. One pair of reads from the
[Linux scheduler counter](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat)
spans all nine loops in each of four processes. This includes the small
loop and checking overhead between samples. Reading once per process
reduces the impact of scheduler accounting intervals. The elapsed times
above use the monotonic clock around each loop and include scheduling delays.

| Task | CRuby | Previous VM | Blood Ruby | VM + adapter |
|---|---:|---:|---:|---:|
| permissions | 3.858 | 11.789 | 7.527 | — |
| diff | 15.281 | 59.651 | 35.005 | — |
| text | 11.937 | 15.424 | 14.221 | 2.643 |
| keys | 16.393 | 55.219 | 28.362 | 7.934 |
| grouping | 4.362 | 6.836 | 5.802 | — |
| concern | 0.764 | 2.373 | 1.755 | — |
| inflector | 52.775 | 313.865 | 128.681 | 65.100 |

### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
| text | 5.017 | 34.525 | 16.402 | 2.832 | 5.79× |
| keys | 4.517 | 29.358 | 28.534 | 8.127 | 3.51× |
| inflector | 21.837 | 31.630 | 131.023 | 65.404 | 2.00× |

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
| `underscore` | 855 | 3675 | 1085 | 3.39× | 7.64 → 2.00 |
| `camelize` | 139 | 2507 | 1072 | 2.34× | 6.60 → 2.00 |
| `humanize` | 72 | 5721 | 1168 | 4.90× | 13.83 → 2.00 |
| `pluralize` | 353 | 14973 | 2493 | 6.01× | 7.20 → 3.00 |
| `singularize` | 326 | 19089 | 2667 | 7.16× | 7.12 → 3.00 |
| `blank?` | 6822 | 206 | 104 | 1.97× | 0.00 → 0.00 |
| `present?` | 2078 | 240 | 150 | 1.60× | 0.00 → 0.00 |
| `presence` | 85 | 322 | 196 | 1.64× | 0.00 → 0.00 |
| `tidy_bytes` | 2444 | 104 | 79 | 1.32× | 0.00 → 0.00 |
| `xml_name_escape` | 1966 | 449 | 134 | 3.34× | 0.35 → 0.35 |
| `html_escape` | 4 | 820 | 683 | 1.20× | 1.00 → 1.00 |
| `unwrapped_html_escape` | 2776 | 250 | 150 | 1.67× | 0.02 → 0.02 |

### Action View attribute rendering

[Replaying the same options](../tools/rails/tag_replay.rb) across six routes produced **1,082** results identical to the original Rails render. The Blood implementation handled **922** of them. Rails handled the rest, including any attribute requiring escaping.

The replay retains the original objects in memory. It checks output bytes, encoding, class, mutability and HTML safety before and after each sample. Each selection runs once in all six possible orders in one process. Medians cover at least 20,000 calls per sample.

| Selection | ns/call | Objects/call | Speedup |
|---|---:|---:|---:|
| Rails | 4113 | 4.04 | 1.00× |
| Only `tag_options` | 2382 | 2.15 | 1.73× |
| Full adapter | 1794 | 2.15 | 2.29× |

## End-to-end requests on CRuby

Each of 48 processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
| Stock | 3335.36 | 314.71 | 259.37, 288.03, 275.06, 278.25, 302.69, 317.69, 407.37, 370.06, 392.99, 365.19, 428.83, 305.83 | 51 |
| Adapter without YAML | 3174.15 | 305.32 | 257.17, 286.40, 277.57, 284.17, 282.66, 338.28, 333.15, 301.07, 334.40, 307.30, 365.46, 318.37 | 51 |
| YAML only | 3335.70 | 264.44 | 233.41, 243.53, 225.82, 285.64, 253.21, 253.22, 274.92, 264.56, 305.86, 271.55, 308.34, 283.39 | 0 |
| Full adapter | 3271.72 | 262.64 | 244.43, 228.02, 241.66, 241.12, 245.62, 281.29, 272.22, 262.37, 297.82, 351.39, 291.91, 270.61 | 0 |

Six-page medians for each complete rotation, in milliseconds.
All rotations contribute equally to the pooled timings above.

| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |
|---|---:|---:|---:|---:|---:|
| 2026-12-27T11:38:32+00:00 | 276.65 | 281.19 | 240.88 | 238.60 | -13.8% |
| 2026-12-27T11:41:20+00:00 | 321.63 | 308.30 | 267.81 | 262.53 | -18.4% |
| 2026-12-27T11:44:27+00:00 | 377.82 | 331.07 | 294.79 | 295.59 | -21.8% |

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
| Boot | 3335.36 | 3271.72 |
| `/` | 20.75 | 14.88 |
| `/login` | 15.74 | 9.69 |
| `/projects` | 54.77 | 45.68 |
| `/issues` | 79.33 | 67.16 |
| `/issues/1` | 104.71 | 82.50 |
| `/projects/ecookbook` | 43.70 | 35.84 |
| **Six-page round** | **314.71** | **262.64** |

Each path has 84 timed observations per configuration. The final row takes the median of
the 84 round totals. The adapter's median was lower in this run. Small differences can reflect run-to-run variation. A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

- `IssuesControllerTest#test_index_grouped_by_created_on_as_pdf`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_nil`
- `IssuesControllerTest#test_index_grouped_by_created_on_if_time_zone_is_utc`

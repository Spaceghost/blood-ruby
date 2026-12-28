# A Rails application as a compatibility test

[Redmine 6.1.7](https://www.redmine.org/projects/redmine/wiki/Download) has issue tracking,
permissions, notifications, HTML views, plugins and a substantial upstream test suite.
Its [SQLite test configuration](https://www.redmine.org/projects/redmine/wiki/RedmineInstall)
runs locally on a single machine. There is no server to start and no external database,
queue or cache in this experiment.

## Run the release without compiling

On Linux x86-64-v3 with glibc 2.34 or newer, use the source archive for
the test scripts and the prebuilt Linux archive for the VM and native
libraries. These commands need rootless Podman, Bash, curl, Python 3,
GNU tar and coreutils. Setup downloads the pinned Ruby image, Redmine and
its gems. The two comparisons run offline against a local SQLite database.

```sh
work=$(mktemp -d)
export BR_RAILS_HOME="$work/redmine"
(
  set -e
  cd "$work"
  base=https://github.com/Spaceghost/blood-ruby/releases/download/v0.14.0
  for file in SHA256SUMS blood-ruby-src.tar.gz blood-ruby-linux-x64-adapters.tar.gz; do
    curl -fsSL --retry 3 "$base/$file" -o "$file"
  done
  sha256sum --check --ignore-missing SHA256SUMS
  tar -xzf blood-ruby-src.tar.gz
  tar -xzf blood-ruby-linux-x64-adapters.tar.gz --wildcards 'blood-ruby/bin/*'
  cd blood-ruby
  tools/rails/redmine setup
  tools/rails/redmine pages
  tools/rails/redmine vm-test
)
```

The page command prints the timing table and saves samples under
`$BR_RAILS_HOME/redmine-6.1.7-report`. The test command writes
`results/redmine-vm.json` in the extracted source tree. Keep the directory
to repeat either check without setup. Delete the temporary directory when
you finish with it.

## Reproduce a run

Use Linux x86-64, rootless Podman, curl, Python 3, Blood 0.0.25, Clang,
Zig and a local CRuby with RubyGems to package the component gems. From
the repository root, run the following.

```sh
BLOOD_CC="$PWD/tools/portable-cc" make build
tools/rails/redmine setup
tools/rails/redmine test
tools/rails/redmine probe
tools/rails/redmine database
tools/rails/redmine measure
```

To compare two standalone VMs, set `BR_PREVIOUS` when running `probe`, `quick`,
`pages` or `all`. To reproduce the release comparison, use the Linux x86-64 binary from
[0.13.0](https://github.com/Spaceghost/blood-ruby/releases/tag/v0.13.0).
From the repository root, after the setup step, run

```sh
previous=$(mktemp -d)
gh release download v0.13.0 --repo Spaceghost/blood-ruby \
  --pattern blood-ruby-linux-x64.tar.gz --dir "$previous"
echo "2b69ec5ae94311c6e52bdca7034e80a6906cc4a88ba2308f8a66a27c6120160b  $previous/blood-ruby-linux-x64.tar.gz" | sha256sum -c -
tar -xzf "$previous/blood-ruby-linux-x64.tar.gz" -C "$previous" blood-ruby
echo "81b223ef1a5adffc2a0277ed8960620344dbe1572c9b0843e8f0544d381a2f9b  $previous/blood-ruby" | sha256sum -c -
BR_PREVIOUS="$previous/blood-ruby" tools/rails/redmine probe
```

After the [native gem checks](#native-gem-checks), run
`BR_PREVIOUS="$previous/blood-ruby" tools/rails/redmine pages` for the full
application comparison. It uses the same four native libraries on both VMs.

The container mounts the previous binary read-only. It runs the same
unmodified Ruby files on both VMs and checks every answer against CRuby.
For each task the driver records nine fresh process samples and 36 warm
samples per interpreter. Each of four fresh processes warms up with ten
calls before starting nine timed loops. The driver reverses runner order
within each pair of sweeps and rotates the starting runner for the second
pair. `samples.direct` records the order, iteration count and raw times.
The adapter is a separate run on the current VM.

When Linux provides [scheduler statistics](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat),
the runner also reads the first field of `/proc/self/schedstat` on the main
thread before and after the nine warmed loops. The median of the four
per-process readings divided by the total calls per process estimates CPU
microseconds per call. It includes the checks between loops, excludes time
waiting to be scheduled, and leaves the elapsed-time samples unchanged.
The same measurement covers the small JSON endpoint.

The optional `tools/rails/redmine quick` runs only the direct workloads, useful
during VM development. Set `BR_CPU` to an allowed Linux CPU number to choose
a benchmark core. Avoid running competing measurements at the same time.
To reproduce the published report, run the [four-way benchmark](../../README.md#compare-the-runtimes)
with the same binary and then `tools/rails/redmine report`. With those four-way
results available, `tools/rails/redmine all` does all the stages in order.
`python3 tools/rails/report.py` regenerates the Markdown from the checked-in JSON
without running the app.

The wrapper verifies the upstream tarball, uses a digest-pinned Ruby 3.4.13
Bookworm image, and installs from [a checksum-bearing lockfile](Redmine.lock).
It adds an isolated test database configuration and the lockfile to a private
checkout. The app, bundle and reports live under `~/.cache/blood-ruby`.
Set `BR_RAILS_HOME` to a fresh directory to start over. The benchmark uses the
upstream code as distributed. Only setup needs network access. Podman disables
networking for migration, fixture loading, tests and measurement. The local
SQLite file and fixture changes are disposable. These tests never contact a
running Redmine deployment.

## Test the adapter against upstream Rails

[`test-activesupport.sh`](test-activesupport.sh) runs the inflector, string
and hash extensions, indifferent access, blank checks, multibyte characters,
multibyte proxies and ERB utilities from [Rails](https://github.com/rails/rails).
The script verifies the pinned archives and extracts just the tests and their
helpers into a temporary directory. It uses the installed gems. No Redmine
checkout or database is needed for this check.

Start with the [local component install](../../docs/components.md#build-and-verify-locally)
and a current CRuby with Bundler, then run the following.

```sh
gem install --no-document 'minitest:~> 5.27.0' logger bigdecimal base64 builder rexml
gem install --no-document activesupport -v 8.0.5.2
gem install --no-document activesupport -v 8.1.4.1
tools/rails/test-activesupport.sh
```

Each row below ran twice on CRuby 4.1.0 with seed 42, first on stock
ActiveSupport and then with all 33 methods enabled. Both configurations
passed with no skips.

| ActiveSupport | Tests per run | Assertions per run |
| --- | ---: | ---: |
| [7.2.4](https://github.com/rails/rails/tree/48e05e6355f9c617758df1ee4f8c3f555d0f3d74/activesupport/test) | 934 | 3,626 |
| [8.0.5.2](https://github.com/rails/rails/tree/235c597b100321b6bd2d62f8df63707f42b25b2d/activesupport/test) | 937 | 3,628 |
| [8.1.4.1](https://github.com/rails/rails/tree/3f290b759c8e2ffe7c257951b1255740751355e4/activesupport/test) | 947 | 3,916 |

On JRuby 10.1 and TruffleRuby Community 40.1, run
`tools/rails/test-activesupport.sh --compare` to compare both configurations
even when stock Rails fails. In the 0.14.0 checks for each Rails version,
JRuby had six failures and two errors and TruffleRuby had five failures.
The failures covered grapheme length and constant lookup on both engines,
plus timestamps and indifferent hash key transforms on JRuby.
Both modes produced the same assertions, failures, errors and backtraces.
The default command still requires a clean run.

## Native gem checks

After `setup`, run the following on Linux with a build of
Blood Ruby, Zig, GNU Make, iconv headers, a C compiler and Cargo. The build steps need the source packages.
The container runs without a network connection.

```sh
tools/build-adapter all
tools/rails/redmine extensions
```

The command compares the two runtimes using the gems installed for Redmine.
It stops on any difference and saves each pair of outputs under the report
directory. These checks run separately from the Rails page timings.

* [Markdown](markdown.rb) renders code, tables, links and other Markdown
  with Commonmarker and traverses its syntax tree. It normalizes the order
  of two HTML attributes before comparing the output.
* [Parser](parser.rb) checks Prism syntax trees, tokens, diagnostics,
  serialization and the comments Rails extracts from a source file. It
  checks native Ripper token positions, events and text separately from
  Prism's translated lexer states. Numeric node IDs can vary by C compiler
  for imaginary literals, so that case compares the value and round trip.
* [Password](password.rb) checks bcrypt's public API and error handling
  with synthetic data. Each interpreter then verifies a fresh test value
  generated by the other over a pipe. The low test cost is for speed.
* [XML](documents.rb) and [HTML4](fragments.rb) check the installed
  Nokogiri gem with CSS, XPath, namespaces, edits, garbage collection
  and serialization. [Node moves](reparent.rb) cover copying, changing
  document owners and retaining child and attribute objects. The
  [Loofah checks](scrub.rb) compare the HTML after stripping and pruning.
* [Messages](messages.rb) exchanges a Unicode string between CRuby and
  Blood Ruby in both directions through Active Support's
  `MessageEncryptor`. It uses the AES-256-CBC and signature combination
  in Redmine's Rails session configuration. A fresh key travels over
  the local pipe with each test message.

## Standalone Redmine tests

After `setup` and the [native gem checks](#native-gem-checks), run
`tools/rails/redmine vm-test` on Linux. This runs the same six original
files as the component test on two standalone interpreters. CRuby and
Blood Ruby each start a new offline container. Each gets its own copy of
the Redmine 6.1.7 archive and the same SQLite snapshot. Filesystem writes
and fixture changes stay inside the container.

| Redmine test class | Tests |
|---|---:|
| IssuesControllerTest | 475 |
| ProjectsControllerTest | 112 |
| AccountControllerTest | 52 |
| IssueTest | 301 |
| ProjectTest | 106 |
| Redmine::PaginationTest | 5 |

The [verified result](../../results/redmine-vm.json) records the executable,
adapter and test file digests. Each interpreter ran 1,051 tests with 4,167
assertions. The same three time zone grouping tests were skipped on both.
The report compares the sorted test names, outcomes, skipped test names
and total assertions, and rejects missing, duplicated or failing tests.
Full per-test logs stay in the local report directory.

Both runs omit the optional development, test and MiniMagick bundle groups
and load the pinned Mocha 4.0.0 test helper directly. Blood Ruby uses the
Linux adapters for Prism, bcrypt, Commonmarker and Nokogiri, its built-in
map implementation and the system SQLite library. Neither run loads the
Blood Ruby Active Support or inflector gems. The separate `test` command
checks those gems inside CRuby.

These are selected model, controller and pagination tests. They exercise
login, issue editing, permissions, mail rendering, HTML selectors, CSV
encodings and PDF generation. Concurrency, background services and the
rest of Redmine's suite remain outside this check.

## Standalone Redmine pages

After `setup` and the [native gem checks](#native-gem-checks), run
`tools/rails/redmine pages`. This optional comparison needs all four
native bridges. The CLI boots the real Redmine 6.1.7 test application on
Rails 7.2.4, using Bundler's locked application dependencies and the seeded
SQLite database. It excludes the development, test-runner and MiniMagick
gem groups. All runtimes leave the Blood Ruby ActiveSupport and inflector
gems off. There is no HTTP server or network connection.

By default four pairs of fresh CRuby and Blood Ruby processes alternate
which starts first on one CPU. Set `BR_PREVIOUS` to compare a second
Blood Ruby release in the same run. The driver runs all six orders of
the three runtimes, so each starts first twice. Each process runs the
[same program](pages.rb) with a private copy of the same database.

Boot measures loading the Rails environment. A first pass through the six
routes warms the application. Six further rounds rotate the starting
route. That gives 24 warm requests per page per runtime by default, or 36
with the previous release included. The timer covers
`Rails.application.call`, reading the body and closing the response.
It excludes making the Rack environment and checking the HTML. The report
shows wall and process CPU time, plus Linux peak RSS over the whole run.

The [validator](pages.py) compares status, content type, title, length and
SHA-256 of each page's HTML across all processes. The only change
before hashing replaces the eight random hexadecimal digits at the end of
19 form names across the six pages. Each process checks all warm responses
against its own first pass. It also checks which saved queries and custom
fields are visible to the anonymous visitor. A changed response, missing
sample or changed binary prevents reporting. The raw samples and medians
go to `redmine-6.1.7-report/pages.json` under the cache directory. Set
`BR_PUBLISH_PAGES=1` when invoking `tools/rails/redmine pages` to update
[the checked-in report](../../results/pages.md) and JSON after validation.

The two-runtime run checks 336 responses. The release comparison checks 756.
Each warm result is the median of the process medians. A six-page time
uses the sum for each round before taking medians. The individual medians
need not add up to that time. Each engine uses its own SQLite library.
This tests anonymous reads on fixtures. It does not establish parity for
logins, writes, plugins, concurrent requests or the full Redmine suite.

## Database check

After `setup`, run `tools/rails/redmine database`. This step runs without
network access. It writes `database.json` and `database.cpu` to the same
report directory as the other probes. Run `tools/rails/redmine report` to
include the query in the [Redmine measurements](../../results/redmine.md).
Use the same CPU and CLI for all steps.

- [SQLite](sqlite.rb) exercises the installed sqlite3 2.5.0 gem, including
  embedded NULs, BLOBs, named binds, statement reuse and error handling.
  CRuby uses the library in the packaged gem. Blood Ruby loads the system
  library. The report records both versions before comparing the output.
- [Active Record](records.rb) creates two related tables in memory with
  Rails 7.2.4. It inserts records, joins the tables, rolls back an update
  and checks validations. The database disappears when the process exits.
- [Open issues](open_issues.rb) runs a small Action Controller endpoint
  with local models. Each request joins issues, projects and issue statuses
  in Redmine's read-only fixture database. The response must have status 200,
  JSON content type, and exactly the four open issues in the ecookbook project.
  This exercises neither Redmine's own controller nor its authorization code.

For the last check, each interpreter starts four times on the same CPU.
The order alternates in pairs. Each process verifies 16 warm-up requests,
then times nine batches of 32 requests with output checks. Divide each
elapsed batch time by 32 for cost per request. On Linux with schedstat,
divide the process's CPU time for the series by 288. The 0.12 binary
cannot run the SQL endpoint and is excluded from this comparison.

## What the three experiments establish

- **Direct execution.** [probe.rb](probe.rb) compares syntax with CRuby,
  tries to boot Redmine, loads the standalone Rails inflector and runs
  [individual workloads](workload.rb) against the original source files. The
  Ruby driver launches separate processes. It rejects timing results when
  the answers differ, a child crashes or a sample is missing. The direct
  workloads use the same include directories with automatic RubyGems
  activation disabled on CRuby. [The inflection comparison](inflections.rb)
  exercises 13 Rails operations on 256 names drawn from Redmine, first on
  stock Blood Ruby and then with the installed component gems. Each run
  must return all 3,328 results in reference order. The [YAML probe](locales.rb)
  also checks every Redmine locale file. It compares collection structure,
  key order, scalar types and bytes against CRuby. The [decimal probe](decimal.rb)
  compares BigDecimal 4.1.4 and ActiveSupport conversions on both engines,
  using the locked bundle and a separate install made by Blood Ruby.
  It checks the version, result types and exact bytes, including
  the integer quotient that BigDecimal 4 returns from `divmod`. The [installed adapter
  test](vm-adapter.rb) runs with just the two local source gems and seven
  archives from the locked bundle. It checks 194 observations before, during
  and after enabling all 31 methods. The script compares stock CRuby with
  Blood Ruby byte for byte. A separate check compresses and restores
  11,000 bytes with the actual `ActiveSupport::Gzip` wrapper.
  The parser check also includes the installed gems' `lib` trees, which
  overlap the Rails source counts. A separate execution check compares
  Rouge's version and generated HTML for a Ruby method with a Unicode comment.
  [support.rb](support.rb) requires `active_support/all` without preloads. It
  exercises nested hashes, durations, leap days, JSON, ERB and query strings.
  [stack.rb](stack.rb) checks Rails model validation, inflections, caching,
  notifications, Pacific time in winter and summer, Rack query parameters
  and Active Record type casts. Both 0.13 and 0.14 load Rails directly.
  The driver compares output byte for byte with the pinned bundle running
  under CRuby.

  [controller.rb](controller.rb) measures a small Rails JSON endpoint. Each
  call sends a fresh Rack environment through `ActionController::Metal`, reads
  a nested query, drains and closes the response and checks the HTTP status,
  content type and JSON bytes. The timer includes those checks. Each process
  warms up for 16 requests and times nine groups of 128. The endpoint uses
  no database, templates or ActiveSupport accelerator.

  With two runtimes, the driver alternates their order over four pairs of
  processes. With `BR_PREVIOUS` set to 0.12 or later, it runs all six orders
  of the three runtimes. Only the 0.12 binary needs RubyGems, Monitor and
  `blood_ruby/concurrent_map` preloaded before the controller test. Older
  binaries participate only in the standalone library comparisons.

  The full Redmine boot uses the installed bundle. Blood Ruby automatically
  applies [the synchronized read fix](../../src/concurrent_map.blood) to
  concurrent-ruby 1.3.8 when it loads the activated gem's `concurrent/map.rb`.
  A second process sets `BLOOD_RUBY_CONCURRENT_MAP=0` to disable this behavior.
  The explicit `require "blood_ruby/concurrent_map"` remains available.
  The adapter looks up the key under the library's mutex, then runs the
  default proc on misses after releasing the lock. It checks stored `nil`
  and `false`, recursive `compute_if_absent` and repeated hits against CRuby.
  The app and its dependencies stay unmodified. The two boot probes run
  without the optional native adapters. Use `pages` or `vm-test` to test
  the complete app with those libraries loaded.
- **Partial adoption.** The stock and component runs use CRuby and Redmine's
  actual issue, project, pagination, account and controller tests, seed 42.
  The opt-in run adds two local source gems, linked against the same Blood
  naming and text code as the interpreter, through an explicit load path and
  [activation file](activate.rb). The report checks test identities,
  assertions, failures, errors and skipped test names.
- **Method and request timings.** [requests.rb](requests.rb) calls Rails through
  Rack, drains and closes the response, and checks six pages. A separate
  untimed pass captures calls to `underscore`, `camelize`, `humanize`,
  `pluralize`, `singularize`, `String#blank?`, `present?`, `presence`, `tidy_bytes` and
  the ERB helpers `xml_name_escape`, `html_escape` and `unwrapped_html_escape` during boot and first requests. We record
  plain String inputs to the inflector and preserve subclasses for blank
  and presence checks, symbols for XML names, HTML safety, encodings and
  frozen state. The trace
  stays in the local fixture environment and is deleted at the end.
  [replay.rb](replay.rb) replays that distribution in each
  configuration, preserving order and duplicate calls. Input and output
  digests must match. Reported wall times cover the local test environment,
  with no HTTP transport. A change to one method may have little effect on
  a controller doing SQL, view rendering and authorization.

The page experiment starts four fresh processes for each selection. It
compares stock, naming and text only, YAML output only and the full adapter.
Each group uses one seed for the route shuffles. A balanced Latin square
gives every selection a turn in each position and after each other selection.
There are seven timed rounds per process. Each round includes all six pages.

From 0.10 through 0.12 we used three full rotations of 16 processes.
For 0.13 and 0.14 we ran four rotations per release. The runner
clears the completion marker before each stage and writes the CPU number
only after all of its samples succeed. To pool complete rotations, save
a copy of `results/redmine.json` after each `measure` and
`report` pair. Then run
`python3 tools/rails/report.py --pool first.json second.json third.json fourth.json`.
The report checks the executable, packages, machine, fixture set and each
rotation’s order, timings and outputs. It rejects incomplete stages and
repeated process records, even if only one slot was reused. Each release
since 0.13 uses all 112 six-page rounds per configuration. Individual
rotation medians and the original samples stay in the report. The separate
method and attribute tables use the first replay. Later replays stay in the JSON.
The final report supplies the separate verified VM probe. All rotations must
use identical current and previous binaries and matching adapter gems.

In the pinned CRuby 3.4.13 image, Psych 5.2.2 searches for `stringio` for
each YAML write. The `yaml` selection moves that lookup to installation and
uses Psych's emitter for the final stream. Every process checks a separate
untimed round after its measurements. The report verifies the stream count,
byte, encoding and frozen-state digest, the lookup count, and the active
method list. Other Psych versions keep their own code, so this effect can
vary widely with the bundle. [YAML comparisons](../test-yaml-emitter.rb)
also check options, aliases, class restrictions, exceptions, threads and
custom writers. Run `python3 tools/rails/test_requests.py` to test the
accounting without installing Rails.

See [the current results](../../results/redmine.md) and
[the raw observations](../../results/redmine.json). Passing a syntax check
does not establish execution compatibility. A test that runs on CRuby with
a Blood component says nothing about full interpreter coverage.

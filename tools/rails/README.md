# A Rails application as a compatibility test

[Redmine 6.1.7](https://www.redmine.org/projects/redmine/wiki/Download) has issue tracking,
permissions, notifications, HTML views, plugins and a substantial upstream test suite.
Its [SQLite test configuration](https://www.redmine.org/projects/redmine/wiki/RedmineInstall)
runs locally on a single machine. There is no server to start and no external database,
queue or cache in this experiment.

## Reproduce a run

Use Linux x86-64, rootless Podman, curl, Python 3, Blood 0.0.23, Clang,
Zig and a local CRuby with RubyGems to package the component gems. From
the repository root, run the following.

```sh
BLOOD_CC="$PWD/tools/portable-cc" make build
tools/rails/redmine setup
tools/rails/redmine test
tools/rails/redmine probe
tools/rails/redmine measure
```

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

## What the three experiments establish

- **Direct execution.** [probe.rb](probe.rb) compares syntax with CRuby,
  tries to boot Redmine, loads the standalone Rails inflector and runs
  [individual workloads](workload.rb) against the original source files. The
  Ruby driver launches separate processes. It rejects timing results when
  the answers differ, a child crashes or a sample is missing. The direct
  workloads use the same include directories with automatic RubyGems
  activation disabled on CRuby. Full boot uses the installed bundle.
- **Partial adoption.** The stock and component runs use CRuby and Redmine's
  actual issue, project, pagination, account and controller tests, seed 42.
  The opt-in run adds two local source gems, linked against the same Blood
  naming and text code as the interpreter, through an explicit load path and
  [activation file](activate.rb). The report checks test identities,
  assertions, failures, errors and skipped test names.
- **Method and request timings.** [requests.rb](requests.rb) calls Rails through
  Rack, drains and closes the response, and checks six pages. A separate
  untimed pass captures calls to `underscore`, `camelize`, `String#blank?`
  and `ERB::Util.xml_name_escape` during boot and first requests. We record
  plain String inputs to the inflector and preserve subclasses for blank
  checks, symbols for XML names, encodings, and frozen state. The trace
  stays in the local fixture environment and is deleted at the end.
  [replay.rb](replay.rb) replays that distribution in each
  configuration, preserving order and duplicate calls. Input and output
  digests must match. Reported wall times cover the local test environment,
  with no HTTP transport. A change to one method may have little effect on
  a controller doing SQL, view rendering and authorization.

See [the current results](../../results/redmine.md) and
[the raw observations](../../results/redmine.json). Passing a syntax check
does not establish execution compatibility. A test that runs on CRuby with
a Blood component says nothing about full interpreter coverage.

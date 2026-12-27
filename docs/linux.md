# Blood Ruby on Linux with native adapters

This is the optional Linux x86-64-v3 package for Blood Ruby 0.13.0. It includes
the same interpreter and four shared libraries used in the [Redmine page
measurements](https://github.com/Spaceghost/blood-ruby/blob/v0.13.0/results/pages.md).
You'll need glibc 2.34 or newer and libgcc_s. SQLite and OpenSSL use the
system libraries. Use the smaller [Linux CLI](https://github.com/Spaceghost/blood-ruby/releases/download/v0.13.0/blood-ruby-linux-x64.tar.gz)
if you only need the interpreter.

Extract the archive in a new directory. From the extracted `blood-ruby` directory,
check the files, install the Prism gem and print the local variables in some Ruby code.

```sh
sha256sum -c --quiet SHA256SUMS
tools/with-adapters gem install prism -v 2.3.0
tools/with-adapters -rprism -e 'p Prism.parse("x = 42").value.locals'
```

This prints `[:x]`. The launcher sets library paths for one invocation
and passes all arguments to `bin/blood-ruby`. Run `bin/blood-ruby` directly
to leave these optional libraries off. Use trusted scripts and packages.

| Gem to install | Native support |
| --- | --- |
| `prism` 2.3.0 | Parse and tokenize Ruby source |
| `bcrypt` 3.1.22 | Use the gem's password API |
| `commonmarker` 2.3.2 | Render Markdown with Comrak 0.41.0 |
| `nokogiri` 1.19.8 | Parse XML and HTML4 with libxml2 2.15.4 |

Install only the gems you need. The archive contains the bridges, with
their notices in `notices/native`. Gem sources, Rails, Redmine and their
dependencies are installed separately. Some APIs in these gems are still
unsupported. Blood Ruby cannot load arbitrary CRuby extensions.

[Supported methods and limitations](https://github.com/Spaceghost/blood-ruby/blob/v0.13.0/README.md#native-gems-on-linux)
· [Build and test Redmine](https://github.com/Spaceghost/blood-ruby/tree/v0.13.0/tools/rails)

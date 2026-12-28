# Standalone Redmine pages

Blood Ruby 0.13.0 and CRuby 3.4.13 served the same six routes in
Redmine 6.1.7 with Rails 7.2.4. After warmup, Blood Ruby took **2.13× the wall
time** and **2.04× the CPU time** of CRuby. Neither process used the
ActiveSupport accelerator.

[Raw samples and hashes](pages.json) · [Reproduce](../tools/rails/README.md#standalone-redmine-pages) · [Redmine tests](redmine-vm.json) · [Separate CRuby adapter runs](redmine.md)

| Stage or route | CRuby wall ms | Blood Ruby wall ms | CRuby CPU ms | Blood Ruby CPU ms |
| --- | ---: | ---: | ---: | ---: |
| Load Rails environment | 2522.66 | 2100.83 | 2122.80 | 1824.16 |
| First six requests | 1905.14 | 2904.12 | 1645.71 | 2519.96 |
| Six warm requests | 314.93 | 669.56 | 279.38 | 570.34 |
| Home | 19.74 | 32.05 | 18.03 | 30.30 |
| Login form | 14.00 | 18.89 | 13.14 | 17.83 |
| Projects | 54.04 | 98.60 | 49.48 | 88.40 |
| Issue list | 76.12 | 191.17 | 66.95 | 154.20 |
| Issue 1 | 100.47 | 227.75 | 86.87 | 189.09 |
| eCookbook overview | 43.65 | 89.92 | 38.93 | 76.69 |

Median peak RSS over the process lifetime was **184.0 MiB**
on CRuby and **297.5 MiB** on Blood Ruby (1.62×).
Both used the same locked gems and fixture database. The CRuby sqlite3 gem used
SQLite 3.47.2. Blood Ruby used SQLite 3.40.1 from the container.
Its native gem support for Prism, bcrypt, Commonmarker and Nokogiri was enabled.

Measured on 2026-12-28 UTC with logical CPU 3 of Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz.
The runtimes alternated which went first in 4 pairs of fresh processes.
Each process rendered all six routes once, then 6 more times in rotating order.
Warm figures are the median across processes of each process's median. The
six-page total uses each round's sum, so per-route figures need not sum to it.

All 336 responses matched the reference for their route. The check covered
every byte of HTML after normalizing 19 random form-name
suffixes per round. It also checked the queries and fields visible to an
anonymous visitor. These measurements cover the fixture pages only.

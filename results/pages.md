# Standalone Redmine pages

Blood Ruby 0.13.0 and CRuby 3.4.13 served the same six routes in
Redmine 6.1.7 with Rails 7.2.4. After warmup, Blood Ruby took **1.90× the wall
time** and **2.00× the CPU time** of CRuby. Neither process used the
ActiveSupport accelerator.

[Raw samples and hashes](pages.json) · [Reproduce](../tools/rails/README.md#standalone-redmine-pages) · [Redmine tests](redmine-vm.json) · [Separate CRuby adapter runs](redmine.md)

| Stage or route | CRuby wall ms | Blood Ruby wall ms | CRuby CPU ms | Blood Ruby CPU ms |
| --- | ---: | ---: | ---: | ---: |
| Load Rails environment | 2512.22 | 2140.50 | 2098.22 | 1790.48 |
| First six requests | 1969.34 | 2802.81 | 1653.01 | 2436.26 |
| Six warm requests | 320.33 | 607.99 | 274.29 | 548.76 |
| Home | 20.46 | 31.17 | 17.49 | 28.60 |
| Login form | 14.49 | 17.77 | 13.19 | 17.09 |
| Projects | 51.95 | 100.48 | 47.30 | 87.10 |
| Issue list | 82.37 | 164.67 | 67.36 | 148.05 |
| Issue 1 | 100.35 | 200.71 | 84.81 | 180.66 |
| eCookbook overview | 44.46 | 74.34 | 38.27 | 72.10 |

Median peak RSS over the process lifetime was **184.0 MiB**
on CRuby and **297.5 MiB** on Blood Ruby (1.62×).
Both used the same locked gems and fixture database. The CRuby sqlite3 gem used
SQLite 3.47.2. Blood Ruby used SQLite 3.40.1 from the container.
Its native gem support for Prism, bcrypt, Commonmarker and Nokogiri was enabled.

Measured on 2026-12-27 UTC with logical CPU 3 of Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz.
The runtimes alternated which went first in 4 pairs of fresh processes.
Each process rendered all six routes once, then 6 more times in rotating order.
Warm figures are the median across processes of each process's median. The
six-page total uses each round's sum, so per-route figures need not sum to it.

All 336 responses matched the reference for their route. The check covered
every byte of HTML after normalizing 19 random form-name
suffixes per round. It also checked the queries and fields visible to an
anonymous visitor. These measurements cover the fixture pages only.

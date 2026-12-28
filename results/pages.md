# Standalone Redmine pages

Blood Ruby 0.14.0 and CRuby 3.4.13 served the same six routes in
Redmine 6.1.7 with Rails 7.2.4. After warmup, Blood Ruby took **1.97× the wall
time** and **1.88× the CPU time** of CRuby. All runs left the
ActiveSupport accelerator off.

[Raw samples and hashes](pages.json) · [Reproduce](../tools/rails/README.md#standalone-redmine-pages) · [Redmine tests](redmine-vm.json) · [Separate CRuby adapter runs](redmine.md)

| Stage or route | CRuby wall ms | Blood Ruby wall ms | CRuby CPU ms | Blood Ruby CPU ms |
| --- | ---: | ---: | ---: | ---: |
| Load Rails environment | 2968.22 | 2304.01 | 2121.09 | 1798.35 |
| First six requests | 2381.15 | 3024.93 | 1645.85 | 2399.08 |
| Six warm requests | 381.64 | 751.72 | 288.76 | 543.42 |
| Home | 21.64 | 35.44 | 17.79 | 28.47 |
| Login form | 17.21 | 20.67 | 13.22 | 16.80 |
| Projects | 75.58 | 127.99 | 51.02 | 87.64 |
| Issue list | 96.51 | 197.68 | 70.46 | 142.92 |
| Issue 1 | 115.88 | 249.24 | 89.16 | 175.34 |
| eCookbook overview | 46.02 | 89.51 | 38.71 | 72.28 |

Median peak RSS over the process lifetime was **180.9 MiB**
on CRuby and **294.4 MiB** on Blood Ruby (1.63×).
All processes used the same locked gems and a private copy of the same fixture database. The CRuby sqlite3 gem used
SQLite 3.47.2. Blood Ruby used SQLite 3.40.1 from the container.
Its native gem support for Prism, bcrypt, Commonmarker and Nokogiri was enabled.

Measured on 2026-12-28 UTC with logical CPU 3 of Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz.
All six orders of the three runtimes ran once. Each runtime started first twice.
Each process rendered all six routes once, then 6 more times in rotating order.
Warm figures are the median across processes of each process's median. The
six-page total uses each round's sum, so per-route figures need not sum to it.

All 756 responses matched the reference for their route. The check covered
every byte of HTML after normalizing 19 random form-name
suffixes per round. It also checked the queries and fields visible to an
anonymous visitor. These measurements cover the fixture pages only.

## Blood Ruby 0.13.0 to 0.14.0

Both versions used the same four native gem libraries, with the ActiveSupport accelerator off.
A negative change means less time. The last column counts groups where the newer build used less CPU.

| Stage or route | 0.13.0 wall ms | 0.14.0 wall ms | Wall change | 0.13.0 CPU ms | 0.14.0 CPU ms | CPU change | Less CPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Load Rails environment | 2444.01 | 2304.01 | -5.7% | 1815.59 | 1798.35 | -0.9% | 4 of 6 |
| First six requests | 3040.09 | 3024.93 | -0.5% | 2458.65 | 2399.08 | -2.4% | 4 of 6 |
| Six warm requests | 704.13 | 751.72 | +6.8% | 565.89 | 543.42 | -4.0% | 5 of 6 |
| Home | 33.02 | 35.44 | +7.3% | 29.03 | 28.47 | -1.9% | 3 of 6 |
| Login form | 19.32 | 20.67 | +7.0% | 17.18 | 16.80 | -2.2% | 4 of 6 |
| Projects | 109.17 | 127.99 | +17.2% | 89.43 | 87.64 | -2.0% | 4 of 6 |
| Issue list | 194.63 | 197.68 | +1.6% | 152.18 | 142.92 | -6.1% | 5 of 6 |
| Issue 1 | 215.41 | 249.24 | +15.7% | 174.25 | 175.34 | +0.6% | 3 of 6 |
| eCookbook overview | 103.69 | 89.51 | -13.7% | 75.45 | 72.28 | -4.2% | 3 of 6 |

Median peak RSS rounded to **294.4 MiB** for both releases.

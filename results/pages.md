# First standalone Redmine pages

**Development baseline.** [Blood Ruby at 025d88f](https://github.com/Spaceghost/blood-ruby/commit/025d88f)
and CRuby 3.4.13 rendered matching HTML on six routes in Redmine 6.1.7.
The issue list and issue detail page together account for most of the
warm time. Blood Ruby used **2.37× as much CPU time** for the six warm
requests and **1.69× as much peak memory** over the process lifetime.

[Raw samples and build hashes](pages.json) · [Reproduce the check](../tools/rails/README.md#standalone-redmine-pages)

| Stage or route | CRuby wall ms | Blood Ruby wall ms | CRuby CPU ms | Blood Ruby CPU ms |
| --- | ---: | ---: | ---: | ---: |
| Load Rails environment | 2278.36 | 3308.51 | 2039.95 | 2986.40 |
| First requests, all six | 1702.90 | 3090.81 | 1585.64 | 2994.43 |
| Warm requests, all six | 283.46 | 699.32 | 261.72 | 621.21 |
| Home | 16.61 | 33.59 | 16.40 | 31.59 |
| Login form | 12.52 | 19.96 | 12.23 | 18.33 |
| Projects | 47.97 | 108.66 | 44.81 | 99.16 |
| Issue list | 68.45 | 197.00 | 63.09 | 169.35 |
| Issue 1 | 91.52 | 224.82 | 81.94 | 206.06 |
| eCookbook overview | 38.23 | 102.21 | 36.00 | 83.41 |

Peak RSS was 178.4 MiB on CRuby and 301.2 MiB on Blood Ruby. The CRuby
sqlite3 gem used SQLite 3.47.2. Blood Ruby used the container's 3.40.1.
Both processes used stock Rails 7.2.4 with the same locked gems and
fixture database. The [CRuby component benchmarks](redmine.md) are separate.

The run used logical CPU 3 on an Intel Core i7-9700K. Four pairs of fresh
processes alternated execution order. Each process rendered all six routes
once, then six more times with rotating order. The table gives the median
across processes, taking each process's median round for warm requests.

All 336 responses matched the reference for their route. The comparison
normalized 19 random form-name suffixes per round and covered every byte
of the resulting HTML. The checks also covered which queries and fields
an anonymous visitor could see. They cover these fixture pages only.

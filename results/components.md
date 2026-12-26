# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 13.07× | 2.43× | 2.73× |
| `pluralize` | 6.57× | 2.18× | 3.59× |
| `singularize` | 7.71× | 2.76× | 4.88× |
| `tableize` | 6.07× | 2.61× | 4.04× |
| `classify` | 5.82× | 2.33× | 4.02× |
| `dasherize` | 1.07× | — | — |
| `underscore` | 4.27× | 1.52× | 3.06× |
| `camelize` | 4.35× | 2.02× | — |
| `humanize` | 5.65× | 1.61× | 3.28× |
| `titleize` | 13.01× | 2.89× | 11.15× |
| `parameterize` | 6.22× | 1.71× | — |
| `truncate` | 1.39× | — | — |
| `remove` | 4.72× | — | — |
| `remove!` | 3.31× | — | — |
| `html_escape_once` | 2.59× | — | — |
| `truncate_words` | 37.82× | 2.11× | 1.01× |
| `truncate_bytes` | 170.01× | 22.48× | 9.37× |
| `squish` | 10.30× | 3.56× | 2.02× |
| `squish!` | 8.78× | 4.44× | 2.69× |
| `strip_heredoc` | 15.54× | 6.53× | 3.26× |
| `blank?` | 2.12× | — | — |
| `xml_name_escape` | 4.07× | — | — |
| `json_escape` | 2.22× | — | — |
| `unwrapped_html_escape` | 1.58× | — | — |
| `html_escape` | 1.20× | — | — |
| `present?` | 1.90× | — | — |
| `presence` | 1.78× | — | — |
| `indent` | 8.63× | 5.83× | 7.62× |
| `indent!` | 7.73× | 4.13× | 7.80× |
| `truncate_bytes_unicode` | 6.95× | 3.17× | 2.16× |
| `tidy_bytes` | 1.21× | — | — |
| `tidy_bytes_unicode` | 1.41× | — | — |
| `tidy_bytes_repair` | 11.49× | — | — |
| `tidy_bytes_force` | 5.85× | — | — |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They benefit indirectly when the adapter accelerates methods they call. The `issue_card` row combines five calls to make a slug, a three-word summary, a field label and a model title. That synthetic workload excludes HTML rendering and database queries.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 quotation marks with and without forced conversion. The repair ratios describe damaged input only. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,733.1 | 1,328.7 | 6.66×, 6.57×, 6.53×, 6.57× |
| `singularize` | 10,220.2 | 1,325.2 | 7.49×, 6.62×, 7.80×, 8.03× |
| `tableize` | 10,491.5 | 1,728.1 | 6.01×, 5.98×, 6.13×, 6.14× |
| `classify` | 11,992.7 | 2,059.9 | 5.76×, 5.82×, 5.93×, 6.66× |
| `dasherize` | 217.8 | 203.5 | 1.05×, 1.10×, 1.14×, 1.03× |
| `underscore` | 1,549.1 | 362.5 | 4.31×, 4.33×, 2.89×, 4.21× |
| `camelize` | 1,909.2 | 438.6 | 4.43×, 4.14×, 4.45×, 4.32× |
| `humanize` | 2,350.0 | 415.7 | 5.22×, 5.68×, 5.69×, 5.90× |
| `titleize` | 6,062.0 | 465.8 | 13.27×, 9.99×, 13.42×, 12.76× |
| `parameterize` | 2,368.1 | 380.8 | 6.13×, 6.33×, 6.30×, 6.11× |
| `truncate` | 245.2 | 176.0 | 1.37×, 1.33×, 1.43×, 1.48× |
| `remove` | 1,026.5 | 217.5 | 4.71×, 4.30×, 4.73×, 4.85× |
| `remove!` | 927.1 | 279.7 | 3.27×, 2.81×, 3.35×, 3.51× |
| `html_escape_once` | 3,799.2 | 1,467.2 | 2.58×, 2.59×, 2.56×, 2.62× |
| `truncate_words` | 8,175.2 | 216.2 | 38.72×, 35.63×, 36.96×, 41.11× |
| `truncate_bytes` | 32,122.3 | 188.9 | 170.28×, 170.72×, 147.68×, 179.73× |
| `squish` | 12,276.6 | 1,192.3 | 10.34×, 10.42×, 10.21×, 10.25× |
| `squish!` | 12,136.4 | 1,382.9 | 8.57×, 8.88×, 8.32×, 9.64× |
| `strip_heredoc` | 18,433.2 | 1,185.8 | 15.63×, 15.41×, 15.54×, 15.71× |
| `blank?` | 203.6 | 96.1 | 2.15×, 2.14×, 2.11×, 2.04× |
| `xml_name_escape` | 420.0 | 103.2 | 4.06×, 4.09×, 4.06×, 4.15× |
| `json_escape` | 4,943.7 | 2,230.1 | 2.23×, 2.20×, 2.08×, 2.29× |
| `unwrapped_html_escape` | 193.5 | 122.5 | 1.56×, 1.58×, 1.59×, 1.57× |
| `html_escape` | 442.9 | 368.7 | 1.18×, 1.22×, 1.18×, 1.20× |
| `present?` | 231.0 | 121.4 | 1.93×, 1.87×, 1.92×, 1.90× |
| `presence` | 256.8 | 144.4 | 1.82×, 1.77×, 1.74×, 1.86× |
| `indent` | 13,127.3 | 1,521.9 | 8.54×, 8.19×, 8.99×, 8.71× |
| `indent!` | 13,103.8 | 1,695.3 | 7.56×, 6.76×, 7.89×, 8.08× |
| `truncate_bytes_unicode` | 2,880.8 | 414.5 | 7.09×, 6.87×, 6.94×, 6.85× |
| `tidy_bytes` | 89.1 | 73.6 | 1.19×, 1.24×, 1.07×, 1.16× |
| `tidy_bytes_unicode` | 151.4 | 107.5 | 1.31×, 1.59×, 1.34×, 1.47× |
| `tidy_bytes_repair` | 2,642.0 | 229.9 | 11.59×, 11.42×, 11.83×, 11.13× |
| `tidy_bytes_force` | 1,338.9 | 229.0 | 5.83×, 5.96×, 5.89×, 5.19× |
| `issue_card` | 25,848.8 | 1,977.4 | 12.67×, 13.36×, 13.24×, 12.97× |

### CRuby allocations per operation

We divide the change in `GC.stat(:total_allocated_objects)` by the number of calls. This includes the common benchmark loop. Ruby's counter excludes memory directly allocated outside the Ruby heap.

| Workload | Stock | Adapter |
| --- | ---: | ---: |
| `pluralize` | 5.16 | 1.00 |
| `singularize` | 5.16 | 1.00 |
| `tableize` | 9.85 | 2.00 |
| `classify` | 13.23 | 4.00 |
| `dasherize` | 1.00 | 1.00 |
| `underscore` | 4.63 | 1.00 |
| `camelize` | 9.40 | 1.00 |
| `humanize` | 10.96 | 1.00 |
| `titleize` | 23.48 | 1.00 |
| `parameterize` | 6.00 | 1.00 |
| `truncate` | 2.50 | 1.00 |
| `remove` | 8.00 | 1.00 |
| `remove!` | 7.00 | 2.00 |
| `html_escape_once` | 12.00 | 3.00 |
| `truncate_words` | 19.50 | 1.00 |
| `truncate_bytes` | 97.00 | 1.00 |
| `squish` | 6.00 | 1.00 |
| `squish!` | 6.00 | 3.00 |
| `strip_heredoc` | 34.36 | 1.00 |
| `blank?` | 0.00 | 0.00 |
| `xml_name_escape` | 0.00 | 0.00 |
| `json_escape` | 22.00 | 1.50 |
| `unwrapped_html_escape` | 0.00 | 0.00 |
| `html_escape` | 1.79 | 1.79 |
| `present?` | 0.00 | 0.00 |
| `presence` | 0.00 | 0.00 |
| `indent` | 9.00 | 1.00 |
| `indent!` | 9.00 | 3.00 |
| `truncate_bytes_unicode` | 7.00 | 1.00 |
| `tidy_bytes` | 0.00 | 0.00 |
| `tidy_bytes_unicode` | 1.00 | 1.00 |
| `tidy_bytes_repair` | 9.00 | 1.00 |
| `tidy_bytes_force` | 3.00 | 1.00 |
| `issue_card` | 67.14 | 6.00 |

## JRuby

`jruby 10.1.3.1 (4.0.9) 2026-12-03 6335ea54ea OpenJDK 64-Bit Server VM 21.0.13.1+2-LTS on 21.0.13.1+2-LTS +indy +jit [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,726.5 | 4,465.0 | 2.09×, 2.16×, 2.33×, 2.03× |
| `singularize` | 12,153.3 | 4,399.2 | 2.75×, 2.49×, 3.29×, 2.74× |
| `tableize` | 11,734.6 | 4,489.0 | 2.39×, 2.36×, 2.81×, 2.91× |
| `classify` | 13,963.3 | 6,004.6 | 2.36×, 2.05×, 2.29×, 4.84× |
| `dasherize` (control) | 734.2 | 836.1 | 1.14×, 0.40×, 1.00×, 0.38× |
| `underscore` | 2,746.1 | 1,804.2 | 3.58×, 1.31×, 0.69×, 1.47× |
| `camelize` | 1,773.9 | 877.4 | 1.87×, 2.07×, 2.18×, 2.19× |
| `humanize` | 2,058.6 | 1,276.1 | 1.92×, 2.57×, 1.14×, 1.37× |
| `titleize` | 4,609.2 | 1,593.4 | 2.93×, 3.06×, 5.28×, 1.60× |
| `parameterize` | 2,589.2 | 1,511.0 | 2.16×, 2.29×, 1.30×, 1.86× |
| `truncate` (control) | 1,080.5 | 1,167.1 | 0.91×, 0.96×, 0.67×, 1.18× |
| `remove` (control) | 1,180.0 | 1,032.8 | 1.27×, 0.90×, 1.73×, 0.56× |
| `remove!` (control) | 962.7 | 1,451.3 | 1.25×, 0.57×, 0.81×, 0.26× |
| `html_escape_once` (control) | 4,282.5 | 4,111.1 | 0.39×, 1.13×, 2.18×, 0.69× |
| `truncate_words` | 3,660.6 | 1,732.9 | 1.60×, 2.62×, 5.96×, 1.50× |
| `truncate_bytes` | 31,621.6 | 1,406.5 | 42.30×, 22.69×, 24.75×, 19.39× |
| `squish` | 9,922.1 | 2,788.5 | 3.42×, 3.63×, 3.70×, 3.51× |
| `squish!` | 10,015.5 | 2,257.3 | 4.89×, 3.61×, 4.85×, 7.21× |
| `strip_heredoc` | 20,397.2 | 3,123.8 | 5.81×, 5.47×, 6.41×, 10.63× |
| `blank?` (control) | 278.2 | 205.2 | 1.24×, 1.27×, 1.16×, 2.70× |
| `xml_name_escape` (control) | 625.5 | 915.1 | 0.79×, 1.34×, 0.55×, 0.58× |
| `json_escape` (control) | 3,900.4 | 3,700.9 | 1.56×, 1.01×, 1.07×, 0.54× |
| `unwrapped_html_escape` (control) | 527.3 | 746.6 | 0.66×, 0.66×, 0.69×, 0.75× |
| `html_escape` (control) | 1,419.1 | 981.0 | 0.93×, 1.77×, 1.97×, 1.83× |
| `present?` (control) | 241.0 | 307.9 | 1.07×, 0.22×, 0.64×, 1.08× |
| `presence` (control) | 408.8 | 694.5 | 0.97×, 0.41×, 1.01×, 1.06× |
| `indent` | 15,460.0 | 2,652.6 | 6.85×, 2.64×, 6.57×, 5.37× |
| `indent!` | 15,055.2 | 3,641.0 | 4.07×, 3.07×, 5.46×, 3.60× |
| `truncate_bytes_unicode` | 4,080.5 | 1,287.1 | 4.52×, 2.49×, 2.89×, 3.95× |
| `tidy_bytes` (control) | 440.4 | 318.2 | 5.56×, 1.73×, 0.20×, 2.34× |
| `tidy_bytes_unicode` (control) | 500.9 | 375.6 | 1.05×, 2.36×, 0.78×, 0.59× |
| `tidy_bytes_repair` (control) | 3,019.9 | 3,147.7 | 1.02×, 1.01×, 0.89×, 0.94× |
| `tidy_bytes_force` (control) | 4,490.8 | 4,476.2 | 0.69×, 0.81×, 0.81×, 1.26× |
| `issue_card` | 13,482.3 | 5,549.0 | 1.72×, 2.83×, 2.87×, 2.20× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 12,844.9 | 3,578.0 | 5.82×, 2.97×, 4.48×, 1.62× |
| `singularize` | 17,204.8 | 3,529.0 | 6.05×, 4.37×, 5.42×, 2.83× |
| `tableize` | 26,858.3 | 6,653.0 | 3.83×, 4.61×, 2.38×, 3.28× |
| `classify` | 26,865.5 | 6,689.4 | 3.68×, 4.19×, 4.23×, 3.78× |
| `dasherize` (control) | 1,131.6 | 1,143.4 | 1.04×, 0.87×, 0.55×, 2.82× |
| `underscore` | 8,287.0 | 2,707.3 | 3.99×, 2.85×, 2.09×, 2.44× |
| `camelize` (control) | 4,482.4 | 3,519.0 | 2.09×, 1.04×, 1.01×, 1.14× |
| `humanize` | 7,518.6 | 2,292.6 | 1.60×, 5.23×, 0.84×, 4.98× |
| `titleize` | 24,890.4 | 2,231.4 | 13.93×, 9.49×, 11.49×, 9.96× |
| `parameterize` (control) | 3,913.3 | 1,974.9 | 3.93×, 2.50×, 1.62×, 0.85× |
| `truncate` (control) | 1,198.9 | 874.7 | 0.33×, 1.04×, 2.53×, 2.29× |
| `remove` (control) | 1,632.6 | 1,527.1 | 1.07×, 0.84×, 1.28×, 0.58× |
| `remove!` (control) | 1,085.7 | 1,722.2 | 0.11×, 0.50×, 0.82×, 1.98× |
| `html_escape_once` (control) | 7,327.5 | 5,448.6 | 2.16×, 2.46×, 0.84×, 0.62× |
| `truncate_words` | 3,924.2 | 3,902.7 | 0.82×, 1.16×, 1.01×, 1.14× |
| `truncate_bytes` | 36,648.9 | 3,912.0 | 8.99×, 9.80×, 15.07×, 4.33× |
| `squish` | 10,832.0 | 5,365.0 | 2.04×, 1.88×, 1.67×, 2.95× |
| `squish!` | 10,587.8 | 3,935.1 | 2.92×, 2.73×, 2.19×, 2.45× |
| `strip_heredoc` | 15,219.4 | 4,662.5 | 2.87×, 2.82×, 5.40×, 2.40× |
| `blank?` (control) | 254.5 | 118.4 | 1.04×, 1.74×, 3.20×, 2.71× |
| `xml_name_escape` (control) | 1,599.3 | 2,777.5 | 18.42×, 1.03×, 0.09×, 0.10× |
| `json_escape` (control) | 14,663.1 | 4,368.6 | 1.82×, 3.08×, 3.90×, 3.63× |
| `unwrapped_html_escape` (control) | 589.0 | 633.0 | 1.60×, 0.73×, 7.22×, 0.93× |
| `html_escape` (control) | 1,422.1 | 1,495.6 | 0.09×, 1.60×, 2.89×, 2.48× |
| `present?` (control) | 210.2 | 448.3 | 1.42×, 0.13×, 0.18×, 0.83× |
| `presence` (control) | 559.8 | 656.6 | 0.74×, 1.22×, 1.13×, 0.26× |
| `indent` | 33,446.4 | 4,387.4 | 7.87×, 6.17×, 8.73×, 7.53× |
| `indent!` | 31,009.2 | 3,976.3 | 7.13×, 8.55×, 8.09×, 7.90× |
| `truncate_bytes_unicode` | 7,494.8 | 3,467.1 | 0.80×, 2.58×, 2.33×, 2.91× |
| `tidy_bytes` (control) | 498.1 | 518.4 | 1.57×, 0.18×, 0.94×, 1.04× |
| `tidy_bytes_unicode` (control) | 956.1 | 880.3 | 0.66×, 1.54×, 0.99×, 0.99× |
| `tidy_bytes_repair` (control) | 7,537.4 | 4,976.3 | 2.20×, 0.93×, 1.93×, 1.02× |
| `tidy_bytes_force` (control) | 6,968.9 | 5,100.8 | 4.23×, 0.95×, 1.79×, 1.05× |
| `issue_card` | 45,571.1 | 16,718.6 | 3.35×, 2.45×, 2.09×, 3.50× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

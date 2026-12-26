# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 14.09× | 2.39× | 3.07× |
| `pluralize` | 6.71× | 2.16× | 2.68× |
| `singularize` | 7.54× | 2.58× | 3.57× |
| `tableize` | 6.24× | 2.13× | 4.21× |
| `classify` | 5.87× | 2.57× | 2.57× |
| `dasherize` | 1.14× | — | — |
| `underscore` | 4.27× | 1.12× | 5.73× |
| `camelize` | 4.44× | 1.08× | — |
| `humanize` | 5.50× | 1.15× | 1.20× |
| `titleize` | 13.65× | 4.41× | 8.60× |
| `parameterize` | 6.48× | 1.87× | — |
| `truncate` | 1.55× | — | — |
| `truncate_separator` | 1.29× | — | — |
| `truncate_unicode` | 1.87× | — | — |
| `remove` | 5.04× | — | — |
| `remove!` | 3.53× | — | — |
| `html_escape_once` | 2.68× | — | — |
| `truncate_words` | 39.56× | 2.80× | 3.27× |
| `truncate_words_omission` | 24.55× | 2.39× | 2.70× |
| `truncate_words_separator` | 10.89× | 1.00× | 4.66× |
| `truncate_words_long` | 13.75× | 5.65× | 9.45× |
| `truncate_bytes_no_omission` | 106.80× | 26.89× | 10.04× |
| `truncate_bytes_marker` | 5.76× | 3.40× | 1.56× |
| `truncate_bytes` | 169.69× | 18.93× | 10.75× |
| `squish` | 9.45× | 3.45× | 2.69× |
| `squish!` | 7.51× | 2.28× | 2.30× |
| `strip_heredoc` | 15.68× | 7.04× | 4.45× |
| `blank?` | 2.13× | — | — |
| `xml_name_escape` | 4.24× | 0.68× | 1.55× |
| `xml_name_escape_unicode` | 6.15× | 1.84× | 1.25× |
| `json_escape` | 2.51× | — | — |
| `unwrapped_html_escape` | 1.64× | — | — |
| `html_escape` | 1.21× | — | — |
| `present?` | 1.87× | — | — |
| `presence` | 1.81× | — | — |
| `indent` | 7.45× | 5.89× | 7.76× |
| `indent!` | 7.01× | 5.14× | 8.46× |
| `truncate_bytes_unicode` | 6.76× | 3.42× | 2.09× |
| `tidy_bytes` | 1.16× | 1.14× | 0.95× |
| `tidy_bytes_unicode` | 1.21× | 0.54× | 0.26× |
| `tidy_bytes_repair` | 11.75× | 4.42× | 1.69× |
| `tidy_bytes_force` | 5.73× | 3.35× | 1.34× |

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
| `pluralize` | 8,917.6 | 1,329.9 | 6.21×, 6.66×, 6.67×, 6.86× |
| `singularize` | 10,296.5 | 1,366.0 | 7.46×, 8.11×, 7.00×, 7.39× |
| `tableize` | 10,999.8 | 1,762.5 | 6.45×, 6.27×, 6.06×, 5.85× |
| `classify` | 12,468.0 | 2,124.3 | 5.72×, 5.77×, 5.80×, 6.02× |
| `dasherize` | 221.0 | 194.2 | 1.15×, 1.16×, 1.14×, 1.12× |
| `underscore` | 1,608.8 | 377.0 | 4.17×, 4.43×, 4.54×, 4.08× |
| `camelize` | 1,932.1 | 435.6 | 4.40×, 4.42×, 4.12×, 4.58× |
| `humanize` | 2,433.8 | 442.7 | 5.78×, 5.24×, 5.65×, 5.35× |
| `titleize` | 6,320.3 | 463.0 | 13.14×, 14.54×, 12.39×, 13.87× |
| `parameterize` | 2,461.4 | 380.1 | 6.09×, 6.57×, 6.51×, 6.48× |
| `truncate` | 250.2 | 160.9 | 1.56×, 1.82×, 1.22×, 1.55× |
| `truncate_separator` | 401.9 | 311.1 | 1.34×, 1.84×, 0.96×, 1.24× |
| `truncate_unicode` | 868.2 | 464.2 | 2.34×, 1.82×, 1.73×, 1.96× |
| `remove` | 1,070.8 | 212.3 | 4.92×, 5.03×, 3.85×, 7.49× |
| `remove!` | 977.6 | 277.0 | 3.34×, 3.47×, 3.53×, 4.27× |
| `html_escape_once` | 4,028.2 | 1,501.0 | 2.78×, 2.65×, 2.60×, 2.58× |
| `truncate_words` | 8,474.2 | 214.2 | 39.77×, 39.36×, 33.31×, 41.95× |
| `truncate_words_omission` | 8,921.6 | 363.4 | 23.96×, 25.59×, 27.41×, 22.54× |
| `truncate_words_separator` | 4,372.8 | 401.6 | 14.52×, 11.29×, 9.54×, 10.26× |
| `truncate_words_long` | 13,941.6 | 1,013.6 | 14.36×, 13.08×, 16.36×, 12.03× |
| `truncate_bytes_no_omission` | 34,156.0 | 319.8 | 121.99×, 94.03×, 107.36×, 106.24× |
| `truncate_bytes_marker` | 2,918.5 | 507.0 | 6.03×, 6.08×, 5.75×, 5.26× |
| `truncate_bytes` | 33,419.3 | 196.9 | 177.74×, 183.54×, 155.36×, 184.07× |
| `squish` | 13,710.3 | 1,450.6 | 10.79×, 8.47×, 7.08×, 10.25× |
| `squish!` | 12,557.0 | 1,672.7 | 7.35×, 7.67×, 7.54×, 6.99× |
| `strip_heredoc` | 19,307.1 | 1,231.1 | 15.82×, 15.94×, 11.89×, 16.57× |
| `blank?` | 202.2 | 95.0 | 2.12×, 2.12×, 2.20×, 2.13× |
| `xml_name_escape` | 439.8 | 103.8 | 3.99×, 4.32×, 6.22×, 4.07× |
| `xml_name_escape_unicode` | 3,781.7 | 615.3 | 5.98×, 6.54×, 6.32×, 5.99× |
| `json_escape` | 5,221.3 | 2,080.6 | 2.38×, 2.60×, 1.42×, 2.61× |
| `unwrapped_html_escape` | 194.2 | 118.3 | 1.57×, 1.63×, 1.65×, 1.69× |
| `html_escape` | 459.5 | 380.7 | 1.26×, 1.13×, 1.16×, 1.31× |
| `present?` | 228.8 | 122.1 | 1.87×, 1.83×, 1.89×, 1.95× |
| `presence` | 257.3 | 141.9 | 1.88×, 1.72×, 1.76×, 2.07× |
| `indent` | 13,581.5 | 1,822.2 | 7.41×, 7.49×, 6.72×, 8.12× |
| `indent!` | 13,827.5 | 1,971.5 | 6.57×, 7.72×, 7.23×, 6.68× |
| `truncate_bytes_unicode` | 2,961.8 | 438.1 | 6.38×, 7.17×, 7.94×, 6.95× |
| `tidy_bytes` | 86.8 | 75.1 | 1.17×, 1.14×, 1.35×, 1.15× |
| `tidy_bytes_unicode` | 142.9 | 117.8 | 1.23×, 1.20×, 1.15×, 1.30× |
| `tidy_bytes_repair` | 2,732.6 | 232.6 | 10.54×, 11.65×, 11.71×, 11.88× |
| `tidy_bytes_force` | 1,454.0 | 253.8 | 5.16×, 7.01×, 5.26×, 5.93× |
| `issue_card` | 28,260.9 | 2,005.5 | 14.33×, 14.17×, 10.82×, 14.25× |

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
| `truncate_separator` | 2.50 | 2.00 |
| `truncate_unicode` | 3.00 | 2.00 |
| `remove` | 8.00 | 1.00 |
| `remove!` | 7.00 | 2.00 |
| `html_escape_once` | 12.00 | 3.00 |
| `truncate_words` | 19.50 | 1.00 |
| `truncate_words_omission` | 19.50 | 2.00 |
| `truncate_words_separator` | 17.00 | 2.00 |
| `truncate_words_long` | 20.50 | 2.00 |
| `truncate_bytes_no_omission` | 100.00 | 3.00 |
| `truncate_bytes_marker` | 7.00 | 2.00 |
| `truncate_bytes` | 97.00 | 1.00 |
| `squish` | 6.00 | 1.00 |
| `squish!` | 6.00 | 3.00 |
| `strip_heredoc` | 34.36 | 1.00 |
| `blank?` | 0.00 | 0.00 |
| `xml_name_escape` | 0.00 | 0.00 |
| `xml_name_escape_unicode` | 7.00 | 1.00 |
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
| `pluralize` | 9,710.7 | 4,488.5 | 2.18×, 2.15×, 2.72×, 1.98× |
| `singularize` | 11,786.4 | 4,572.3 | 2.63×, 3.30×, 2.73×, 2.18× |
| `tableize` | 11,554.1 | 5,428.6 | 1.66×, 1.82×, 2.52×, 2.83× |
| `classify` | 13,672.4 | 5,314.1 | 2.75×, 1.97×, 2.62×, 2.43× |
| `dasherize` (control) | 209.4 | 1,033.1 | 0.17×, 0.17×, 0.25×, 0.24× |
| `underscore` | 1,426.9 | 1,278.4 | 5.02×, 1.37×, 0.88×, 1.27× |
| `camelize` | 2,423.7 | 2,246.3 | 2.50×, 0.90×, 1.97×, 0.63× |
| `humanize` | 1,883.0 | 1,638.3 | 1.20×, 1.10×, 1.83×, 2.51× |
| `titleize` | 4,632.3 | 1,050.5 | 3.47×, 4.84×, 5.03×, 4.25× |
| `parameterize` | 2,245.1 | 1,198.8 | 2.13×, 1.99×, 1.83×, 0.40× |
| `truncate` (control) | 247.4 | 948.7 | 0.03×, 0.41×, 0.74×, 0.99× |
| `truncate_separator` (control) | 444.5 | 441.4 | 0.80×, 1.18×, 1.42×, 0.99× |
| `truncate_unicode` (control) | 2,087.7 | 1,690.9 | 1.30×, 1.05×, 0.69×, 1.69× |
| `remove` (control) | 1,055.8 | 1,250.5 | 1.06×, 0.83×, 0.86×, 0.91× |
| `remove!` (control) | 1,106.4 | 1,322.9 | 0.82×, 0.95×, 0.88×, 0.86× |
| `html_escape_once` (control) | 4,414.0 | 3,147.6 | 1.38×, 2.06×, 1.13×, 1.20× |
| `truncate_words` | 3,252.5 | 1,159.8 | 4.32×, 2.49×, 2.52×, 2.12× |
| `truncate_words_omission` | 2,630.1 | 1,098.7 | 2.77×, 1.29×, 2.56×, 2.17× |
| `truncate_words_separator` | 1,282.0 | 1,281.6 | 1.03×, 0.10×, 1.70×, 1.88× |
| `truncate_words_long` | 13,206.4 | 2,336.9 | 2.70×, 3.89×, 9.89×, 6.87× |
| `truncate_bytes_no_omission` | 38,752.1 | 1,441.2 | 29.54×, 27.59×, 29.50×, 16.97× |
| `truncate_bytes_marker` | 4,266.9 | 1,254.5 | 3.24×, 1.75×, 3.62×, 3.44× |
| `truncate_bytes` | 35,236.2 | 1,861.5 | 43.16×, 21.13×, 17.24×, 12.69× |
| `squish` | 9,585.6 | 2,778.1 | 4.46×, 3.46×, 2.47×, 3.18× |
| `squish!` | 9,585.4 | 4,195.8 | 4.52×, 1.44×, 2.48×, 2.12× |
| `strip_heredoc` | 20,466.2 | 2,905.9 | 10.35×, 7.69×, 6.20×, 6.26× |
| `blank?` (control) | 240.6 | 286.3 | 0.70×, 0.37×, 1.38×, 0.99× |
| `xml_name_escape` | 558.0 | 820.7 | 0.88×, 0.39×, 1.07×, 1.01× |
| `xml_name_escape_unicode` | 3,433.6 | 1,869.0 | 2.23×, 1.32×, 1.86×, 1.87× |
| `json_escape` (control) | 4,087.7 | 4,088.3 | 1.16×, 0.94×, 0.92×, 0.98× |
| `unwrapped_html_escape` (control) | 367.4 | 268.7 | 0.40×, 1.93×, 0.87×, 0.88× |
| `html_escape` (control) | 1,105.2 | 955.1 | 1.04×, 1.56×, 0.74×, 1.35× |
| `present?` (control) | 306.6 | 345.0 | 0.79×, 0.70×, 1.41×, 1.05× |
| `presence` (control) | 286.2 | 377.9 | 0.72×, 0.80×, 0.90×, 0.47× |
| `indent` | 15,475.5 | 2,628.0 | 7.28×, 5.79×, 5.77×, 4.72× |
| `indent!` | 15,251.0 | 2,965.7 | 7.25×, 5.71×, 3.28×, 4.64× |
| `truncate_bytes_unicode` | 4,210.3 | 1,232.3 | 4.28×, 2.39×, 2.94×, 4.49× |
| `tidy_bytes` | 116.7 | 102.7 | 0.70×, 0.38×, 1.52×, 5.66× |
| `tidy_bytes_unicode` | 849.5 | 1,567.5 | 0.11×, 0.73×, 1.17×, 0.48× |
| `tidy_bytes_repair` | 4,460.8 | 1,010.2 | 2.59×, 7.15×, 6.92×, 3.17× |
| `tidy_bytes_force` | 2,762.8 | 824.8 | 3.09×, 2.05×, 2.20×, 4.64× |
| `issue_card` | 14,128.0 | 5,901.5 | 3.02×, 2.10×, 2.80×, 1.65× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 12,914.7 | 4,813.5 | 1.41×, 3.47×, 3.37×, 2.21× |
| `singularize` | 17,568.0 | 4,916.3 | 2.55×, 5.10×, 2.12×, 5.54× |
| `tableize` | 28,468.2 | 6,759.0 | 4.72×, 3.91×, 2.96×, 4.97× |
| `classify` | 24,591.8 | 9,577.8 | 2.73×, 1.36×, 4.43×, 2.45× |
| `dasherize` (control) | 995.3 | 1,881.7 | 0.88×, 1.34×, 0.35×, 0.47× |
| `underscore` | 13,768.3 | 2,404.6 | 7.03×, 4.65×, 5.65×, 4.02× |
| `camelize` (control) | 4,668.2 | 4,298.7 | 1.21×, 1.20×, 1.81×, 0.93× |
| `humanize` | 4,136.0 | 3,449.1 | 0.75×, 1.39×, 1.23×, 1.23× |
| `titleize` | 24,198.9 | 2,813.8 | 5.82×, 11.10×, 5.00×, 7.28× |
| `parameterize` (control) | 1,867.0 | 2,324.1 | 0.76×, 0.85×, 0.75×, 1.06× |
| `truncate` (control) | 960.8 | 1,038.0 | 1.47×, 1.85×, 0.46×, 0.65× |
| `truncate_separator` (control) | 1,314.6 | 1,963.7 | 4.89×, 0.55×, 0.84×, 0.31× |
| `truncate_unicode` (control) | 1,164.0 | 2,080.7 | 0.26×, 1.24×, 2.32×, 0.95× |
| `remove` (control) | 1,656.1 | 2,941.1 | 0.37×, 0.74×, 0.91×, 0.57× |
| `remove!` (control) | 1,353.2 | 1,674.5 | 2.32×, 1.06×, 0.53×, 0.33× |
| `html_escape_once` (control) | 4,661.7 | 5,893.8 | 1.24×, 0.83×, 0.74×, 0.62× |
| `truncate_words` | 3,312.7 | 1,012.8 | 2.63×, 6.00×, 3.31×, 2.97× |
| `truncate_words_omission` | 3,387.6 | 1,253.9 | 4.65×, 3.06×, 4.62×, 0.38× |
| `truncate_words_separator` | 3,561.1 | 764.4 | 3.54×, 5.55×, 5.52×, 2.22× |
| `truncate_words_long` | 37,549.7 | 3,973.4 | 8.97×, 10.63×, 9.59×, 6.21× |
| `truncate_bytes_no_omission` | 37,413.5 | 3,725.3 | 13.63×, 7.71×, 18.02×, 5.70× |
| `truncate_bytes_marker` | 6,487.8 | 4,163.1 | 1.23×, 2.15×, 1.58×, 1.27× |
| `truncate_bytes` | 39,255.6 | 3,650.4 | 7.53×, 18.08×, 13.57×, 8.86× |
| `squish` | 12,123.9 | 4,500.7 | 2.59×, 3.06×, 2.65×, 2.12× |
| `squish!` | 12,021.5 | 5,219.2 | 1.88×, 2.09×, 3.19×, 3.37× |
| `strip_heredoc` | 17,706.6 | 3,977.8 | 5.03×, 4.36×, 2.63×, 4.54× |
| `blank?` (control) | 364.2 | 346.8 | 0.40×, 0.61×, 1.37×, 0.90× |
| `xml_name_escape` | 1,800.9 | 1,164.8 | 7.33×, 0.47×, 0.98×, 1.42× |
| `xml_name_escape_unicode` | 5,343.8 | 4,267.7 | 0.69×, 1.05×, 2.15×, 0.67× |
| `json_escape` (control) | 11,486.4 | 6,367.0 | 1.01×, 2.05×, 1.60×, 3.64× |
| `unwrapped_html_escape` (control) | 976.1 | 830.7 | 0.63×, 1.00×, 1.61×, 0.84× |
| `html_escape` (control) | 2,817.9 | 712.5 | 0.70×, 1.24×, 12.19×, 4.61× |
| `present?` (control) | 232.3 | 250.8 | 1.02×, 0.56×, 1.32×, 0.47× |
| `presence` (control) | 458.6 | 661.7 | 0.87×, 0.88×, 2.55×, 0.17× |
| `indent` | 31,798.4 | 4,096.1 | 6.54×, 8.10×, 7.32×, 9.43× |
| `indent!` | 35,980.8 | 4,255.4 | 3.21×, 8.31×, 9.53×, 8.60× |
| `truncate_bytes_unicode` | 7,268.2 | 3,478.9 | 1.61×, 2.26×, 1.76×, 2.82× |
| `tidy_bytes` | 606.1 | 637.7 | 0.96×, 0.93×, 0.81×, 10.59× |
| `tidy_bytes_unicode` | 496.6 | 1,915.3 | 0.16×, 0.78×, 0.19×, 0.43× |
| `tidy_bytes_repair` | 5,704.4 | 3,372.9 | 1.35×, 1.84×, 2.39×, 2.13× |
| `tidy_bytes_force` | 4,351.3 | 3,254.2 | 1.11×, 0.76×, 1.56×, 2.01× |
| `issue_card` | 47,730.9 | 15,540.8 | 1.93×, 2.85×, 3.30×, 2.95× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

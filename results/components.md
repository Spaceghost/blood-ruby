# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 12.96× | 2.43× | 2.25× |
| `pluralize` | 5.70× | 1.67× | 1.82× |
| `singularize` | 7.16× | 1.58× | 2.07× |
| `tableize` | 6.36× | 2.14× | 2.15× |
| `classify` | 5.85× | 2.56× | 2.58× |
| `dasherize` | 1.06× | — | — |
| `underscore` | 2.78× | 0.60× | 2.53× |
| `camelize` | 4.55× | 1.22× | — |
| `humanize` | 5.43× | 0.84× | 0.88× |
| `titleize` | 10.79× | 6.77× | 4.84× |
| `parameterize` | 5.37× | 1.61× | — |
| `truncate` | 1.74× | — | — |
| `truncate_separator` | 1.34× | — | — |
| `truncate_unicode` | 2.77× | — | — |
| `remove` | 5.65× | — | — |
| `remove!` | 3.25× | — | — |
| `html_escape_once` | 2.43× | — | — |
| `truncate_words` | 37.74× | 4.86× | 2.81× |
| `truncate_words_omission` | 23.55× | 1.21× | 2.43× |
| `truncate_words_separator` | 12.30× | 1.53× | 3.74× |
| `truncate_words_long` | 17.58× | 8.81× | 9.73× |
| `truncate_bytes_no_omission` | 102.70× | 25.44× | 14.91× |
| `truncate_bytes_marker` | 6.02× | 3.88× | 1.96× |
| `truncate_bytes` | 220.45× | 16.12× | 6.65× |
| `squish` | 9.17× | 2.36× | 2.84× |
| `squish!` | 9.44× | 3.32× | 1.91× |
| `strip_heredoc` | 11.31× | 4.33× | 2.08× |
| `blank?` | 1.89× | 1.25× | — |
| `xml_name_escape` | 4.18× | 0.96× | 1.64× |
| `xml_name_escape_unicode` | 5.46× | 1.31× | 0.82× |
| `json_escape` | 2.56× | — | — |
| `unwrapped_html_escape` | 1.68× | — | — |
| `html_escape` | 1.26× | — | — |
| `present?` | 2.03× | 1.11× | — |
| `presence` | 2.01× | 0.95× | — |
| `indent` | 8.34× | 2.38× | 4.97× |
| `indent!` | 6.84× | 4.48× | 7.23× |
| `truncate_bytes_unicode` | 6.83× | 3.27× | 1.20× |
| `tidy_bytes` | 1.19× | 1.91× | 0.65× |
| `tidy_bytes_unicode` | 1.20× | 4.61× | 1.03× |
| `tidy_bytes_repair` | 9.32× | 3.40× | 0.85× |
| `tidy_bytes_force` | 4.85× | 1.27× | 1.22× |
| `deep_stringify_keys` | 4.88× | — | — |
| `deep_symbolize_keys` | 4.06× | — | — |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They benefit indirectly when the adapter accelerates methods they call. The `issue_card` row combines five calls to make a slug, a three-word summary, a field label and a model title. That synthetic workload excludes HTML rendering and database queries.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. For nested keys, we build synthetic issue payloads from those inputs and verify the key types and insertion order at every depth. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 quotation marks with and without forced conversion. The repair ratios describe damaged input only. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,856.3 | 1,553.6 | 6.87×, 6.34×, 5.28×, 6.21× |
| `singularize` | 10,983.6 | 1,534.4 | 8.22×, 6.20×, 7.72×, 7.66× |
| `tableize` | 12,913.2 | 2,029.2 | 7.74×, 6.31×, 4.14×, 7.19× |
| `classify` | 13,091.5 | 2,237.6 | 5.01×, 6.30×, 5.50×, 5.48× |
| `dasherize` | 223.1 | 211.0 | 1.11×, 0.48×, 1.12×, 1.05× |
| `underscore` | 1,615.5 | 581.7 | 2.80×, 2.67×, 3.64×, 2.84× |
| `camelize` | 2,116.9 | 465.7 | 3.91×, 4.06×, 4.75×, 6.47× |
| `humanize` | 2,416.3 | 444.9 | 5.28×, 4.88×, 5.59×, 5.76× |
| `titleize` | 6,262.2 | 580.4 | 19.49×, 9.04×, 13.80×, 8.78× |
| `parameterize` | 2,444.5 | 455.3 | 4.50×, 9.35×, 6.59×, 4.12× |
| `truncate` | 284.3 | 163.0 | 1.52×, 2.12×, 1.66×, 1.92× |
| `truncate_separator` | 433.4 | 324.1 | 0.93×, 1.58×, 1.43×, 1.45× |
| `truncate_unicode` | 1,269.7 | 458.7 | 1.74×, 3.42×, 2.09×, 4.28× |
| `remove` | 1,241.4 | 219.6 | 6.94×, 2.55×, 4.81×, 6.60× |
| `remove!` | 990.8 | 304.4 | 2.66×, 3.29×, 3.39×, 3.72× |
| `html_escape_once` | 4,125.3 | 1,694.9 | 3.22×, 2.18×, 2.67×, 2.39× |
| `truncate_words` | 8,418.1 | 223.0 | 35.61×, 63.57×, 40.82×, 28.64× |
| `truncate_words_omission` | 8,771.3 | 372.4 | 20.71×, 24.01×, 23.13×, 26.37× |
| `truncate_words_separator` | 4,449.7 | 361.9 | 11.89×, 11.72×, 12.40×, 14.14× |
| `truncate_words_long` | 17,744.6 | 1,009.3 | 20.62×, 13.55×, 14.41×, 20.47× |
| `truncate_bytes_no_omission` | 35,531.3 | 346.0 | 163.24×, 87.69×, 121.38×, 43.11× |
| `truncate_bytes_marker` | 2,939.3 | 487.9 | 5.56×, 5.92×, 5.98×, 8.64× |
| `truncate_bytes` | 40,828.7 | 185.2 | 279.90×, 194.32×, 183.63×, 234.27× |
| `squish` | 15,085.8 | 1,645.8 | 9.58×, 10.27×, 9.71×, 8.67× |
| `squish!` | 14,954.9 | 1,584.4 | 9.87×, 8.96×, 6.76×, 15.60× |
| `strip_heredoc` | 19,162.4 | 1,693.8 | 8.67×, 11.00×, 15.95×, 11.63× |
| `blank?` | 201.9 | 106.8 | 1.88×, 1.80×, 1.90×, 2.23× |
| `xml_name_escape` | 446.8 | 106.8 | 4.34×, 5.89×, 3.98×, 3.89× |
| `xml_name_escape_unicode` | 3,755.8 | 687.3 | 5.83×, 5.32×, 6.14×, 4.17× |
| `json_escape` | 5,687.8 | 2,220.9 | 2.76×, 3.38×, 2.37×, 2.36× |
| `unwrapped_html_escape` | 198.0 | 117.9 | 1.49×, 1.83×, 1.65×, 1.70× |
| `html_escape` | 498.8 | 396.6 | 1.28×, 1.69×, 1.26×, 1.24× |
| `present?` | 272.9 | 134.4 | 1.96×, 1.57×, 1.86×, 2.58× |
| `presence` | 312.7 | 155.9 | 2.30×, 2.21×, 2.12×, 1.23× |
| `indent` | 15,370.1 | 1,843.5 | 7.35×, 9.88×, 7.33×, 7.63× |
| `indent!` | 14,824.0 | 2,166.9 | 7.59×, 7.74×, 6.82×, 4.13× |
| `truncate_bytes_unicode` | 2,960.7 | 433.7 | 6.51×, 4.18×, 6.98×, 7.18× |
| `tidy_bytes` | 88.5 | 74.2 | 1.20×, 0.61×, 1.20×, 1.42× |
| `tidy_bytes_unicode` | 157.8 | 131.8 | 1.11×, 1.29×, 1.42×, 1.04× |
| `tidy_bytes_repair` | 2,733.5 | 293.3 | 6.64×, 10.46×, 11.21×, 9.64× |
| `tidy_bytes_force` | 1,403.1 | 289.2 | 6.55×, 4.14×, 5.72×, 4.16× |
| `deep_stringify_keys` | 8,259.8 | 1,692.6 | 3.17×, 4.76×, 5.36×, 5.97× |
| `deep_symbolize_keys` | 7,222.9 | 1,780.9 | 5.88×, 4.09×, 3.84×, 3.90× |
| `issue_card` | 29,755.9 | 2,295.3 | 9.47×, 23.71×, 15.26×, 10.73× |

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
| `deep_stringify_keys` | 24.00 | 7.00 |
| `deep_symbolize_keys` | 24.00 | 7.00 |
| `issue_card` | 67.14 | 6.00 |

## JRuby

`jruby 10.1.3.1 (4.0.9) 2026-12-03 6335ea54ea OpenJDK 64-Bit Server VM 21.0.13.1+2-LTS on 21.0.13.1+2-LTS +indy +jit [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 10,522.3 | 6,301.5 | 2.19×, 2.70×, 1.76×, 1.11× |
| `singularize` | 18,343.8 | 11,589.9 | 2.00×, 1.10×, 2.91×, 1.75× |
| `tableize` | 17,660.8 | 8,271.8 | 1.54×, 1.65×, 6.05×, 1.92× |
| `classify` | 19,091.0 | 7,460.0 | 5.59×, 3.31×, 1.46×, 1.44× |
| `dasherize` (control) | 489.2 | 1,219.3 | 3.31×, 0.14×, 0.12×, 0.73× |
| `underscore` | 1,410.7 | 2,336.1 | 0.54×, 0.69×, 0.80×, 1.04× |
| `camelize` | 1,693.7 | 1,392.2 | 1.67×, 1.88×, 2.08×, 0.91× |
| `humanize` | 2,477.1 | 2,952.7 | 0.69×, 0.71×, 1.41×, 1.09× |
| `titleize` | 9,006.1 | 1,331.2 | 3.13×, 5.15×, 5.03×, 9.26× |
| `parameterize` | 2,673.8 | 1,663.0 | 1.34×, 1.50×, 2.46×, 0.72× |
| `truncate` (control) | 210.3 | 954.9 | 0.73×, 0.20×, 0.50×, 0.14× |
| `truncate_separator` (control) | 314.8 | 419.1 | 0.65×, 0.98×, 4.12×, 0.08× |
| `truncate_unicode` (control) | 1,311.4 | 842.3 | 1.71×, 0.63×, 1.05×, 1.40× |
| `remove` (control) | 732.4 | 985.0 | 1.39×, 1.29×, 0.45×, 0.68× |
| `remove!` (control) | 1,087.7 | 1,080.6 | 1.48×, 0.24×, 0.76×, 2.09× |
| `html_escape_once` (control) | 3,109.9 | 4,369.0 | 0.77×, 0.65×, 0.83×, 0.61× |
| `truncate_words` | 5,054.8 | 1,039.8 | 2.43×, 2.62×, 4.58×, 5.95× |
| `truncate_words_omission` | 2,617.7 | 2,167.1 | 0.49×, 1.64×, 1.02×, 4.58× |
| `truncate_words_separator` | 1,567.9 | 1,021.6 | 1.29×, 1.32×, 2.06×, 1.43× |
| `truncate_words_long` | 18,904.0 | 2,145.0 | 8.02×, 7.59×, 6.88×, 15.30× |
| `truncate_bytes_no_omission` | 43,684.0 | 1,717.3 | 27.71×, 43.96×, 21.72×, 15.06× |
| `truncate_bytes_marker` | 5,687.2 | 1,465.1 | 4.16×, 3.19×, 4.23×, 2.05× |
| `truncate_bytes` | 44,679.7 | 2,771.2 | 17.56×, 37.81×, 8.21×, 26.08× |
| `squish` | 10,908.9 | 4,629.0 | 3.55×, 1.94×, 3.03×, 1.61× |
| `squish!` | 14,680.8 | 4,419.7 | 3.61×, 2.03×, 3.89×, 4.29× |
| `strip_heredoc` | 25,798.9 | 5,958.1 | 3.05×, 5.55×, 10.14×, 3.47× |
| `blank?` | 225.8 | 180.9 | 0.85×, 2.94×, 1.30×, 0.92× |
| `xml_name_escape` | 502.4 | 525.8 | 1.23×, 1.23×, 0.88×, 0.19× |
| `xml_name_escape_unicode` | 3,894.1 | 2,962.5 | 1.46×, 0.66×, 1.65×, 1.97× |
| `json_escape` (control) | 5,583.8 | 5,378.7 | 1.31×, 1.15×, 0.60×, 2.60× |
| `unwrapped_html_escape` (control) | 373.0 | 628.2 | 0.88×, 0.43×, 0.32×, 1.49× |
| `html_escape` (control) | 512.3 | 447.5 | 2.14×, 0.75×, 0.66×, 1.08× |
| `present?` | 255.6 | 230.5 | 6.10×, 0.73×, 1.01×, 0.32× |
| `presence` | 313.0 | 329.2 | 1.32×, 0.74×, 1.23×, 3.02× |
| `indent` | 19,801.0 | 8,329.8 | 1.30×, 3.66×, 2.79×, 2.63× |
| `indent!` | 23,703.3 | 5,296.1 | 2.35×, 2.81×, 6.78×, 5.57× |
| `truncate_bytes_unicode` | 6,275.5 | 1,919.2 | 2.64×, 1.34×, 7.78×, 3.86× |
| `tidy_bytes` | 189.8 | 99.4 | 0.65×, 2.02×, 6.74×, 1.32× |
| `tidy_bytes_unicode` | 1,097.7 | 238.4 | 17.61×, 0.70×, 1.21×, 5.02× |
| `tidy_bytes_repair` | 4,478.0 | 1,317.8 | 3.81×, 1.19×, 2.93×, 4.94× |
| `tidy_bytes_force` | 2,751.6 | 2,174.6 | 0.80×, 1.15×, 2.13×, 2.90× |
| `deep_stringify_keys` (control) | 4,672.5 | 6,576.4 | 0.96×, 0.47×, 0.60×, 1.04× |
| `deep_symbolize_keys` (control) | 4,117.0 | 5,700.6 | 0.97×, 0.60×, 0.78×, 0.48× |
| `issue_card` | 20,184.2 | 8,295.5 | 1.29×, 2.66×, 2.00×, 2.48× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 13,455.8 | 7,382.1 | 1.46×, 3.06×, 2.25×, 2.57× |
| `singularize` | 16,599.7 | 8,008.1 | 0.95×, 1.81×, 4.82×, 3.25× |
| `tableize` | 19,818.1 | 9,221.8 | 2.20×, 2.61×, 1.52×, 3.73× |
| `classify` | 17,584.7 | 6,828.1 | 2.39×, 2.36×, 2.03×, 4.04× |
| `dasherize` (control) | 1,465.1 | 1,404.5 | 0.47×, 1.94×, 2.00×, 0.47× |
| `underscore` | 8,797.6 | 3,472.7 | 1.04×, 3.21×, 2.90×, 2.30× |
| `camelize` (control) | 2,648.6 | 3,337.9 | 0.76×, 1.56×, 0.61×, 1.04× |
| `humanize` | 5,224.1 | 5,910.2 | 0.27×, 3.39×, 0.33×, 1.33× |
| `titleize` | 20,298.0 | 4,193.6 | 5.83×, 5.99×, 4.14×, 5.72× |
| `parameterize` (control) | 4,923.2 | 2,235.9 | 2.34×, 2.83×, 0.82×, 0.74× |
| `truncate` (control) | 810.9 | 1,189.8 | 1.24×, 5.14×, 0.61×, 0.11× |
| `truncate_separator` (control) | 828.5 | 657.4 | 4.92×, 0.99×, 0.98×, 0.21× |
| `truncate_unicode` (control) | 352.3 | 533.7 | 0.81×, 0.87×, 0.07×, 9.38× |
| `remove` (control) | 2,307.5 | 1,700.1 | 1.11×, 1.02×, 2.30×, 0.89× |
| `remove!` (control) | 1,466.0 | 1,740.3 | 1.09×, 0.65×, 1.43×, 1.00× |
| `html_escape_once` (control) | 8,210.2 | 7,914.3 | 1.81×, 1.21×, 0.51×, 1.19× |
| `truncate_words` | 2,698.5 | 959.9 | 4.34×, 2.47×, 2.87×, 0.86× |
| `truncate_words_omission` | 3,407.3 | 1,400.9 | 3.33×, 6.99×, 0.87×, 1.89× |
| `truncate_words_separator` | 4,731.2 | 1,266.5 | 1.52×, 6.88×, 3.82×, 2.64× |
| `truncate_words_long` | 36,389.3 | 3,739.4 | 4.37×, 10.88×, 13.56×, 12.48× |
| `truncate_bytes_no_omission` | 45,109.4 | 3,025.8 | 11.17×, 19.52×, 12.90×, 21.87× |
| `truncate_bytes_marker` | 6,526.3 | 3,333.1 | 1.93×, 1.98×, 1.97×, 1.92× |
| `truncate_bytes` | 37,988.5 | 5,709.4 | 2.79×, 14.13×, 10.78×, 5.45× |
| `squish` | 15,802.5 | 5,570.8 | 3.82×, 2.93×, 1.33×, 3.98× |
| `squish!` | 11,486.6 | 6,008.2 | 1.50×, 1.40×, 2.36×, 2.76× |
| `strip_heredoc` | 8,398.1 | 4,041.9 | 1.72×, 1.75×, 1.95×, 2.39× |
| `blank?` (control) | 236.1 | 373.0 | 0.99×, 1.01×, 1.01×, 0.45× |
| `xml_name_escape` | 1,211.3 | 738.5 | 1.06×, 1.02×, 6.36×, 0.82× |
| `xml_name_escape_unicode` | 5,339.2 | 6,520.9 | 1.06×, 0.33×, 1.62×, 0.76× |
| `json_escape` (control) | 10,441.6 | 5,649.0 | 0.91×, 2.27×, 1.85×, 1.81× |
| `unwrapped_html_escape` (control) | 1,251.5 | 901.1 | 2.29×, 2.56×, 0.57×, 0.17× |
| `html_escape` (control) | 3,240.1 | 514.7 | 1.35×, 14.16×, 0.82×, 9.35× |
| `present?` (control) | 432.1 | 275.9 | 0.75×, 1.46×, 1.57×, 3.36× |
| `presence` (control) | 636.3 | 343.8 | 2.73×, 0.42×, 0.92×, 1.89× |
| `indent` | 35,898.9 | 7,229.1 | 3.77×, 7.52×, 7.87×, 5.74× |
| `indent!` | 32,928.5 | 4,552.7 | 8.60×, 6.09×, 7.83×, 5.04× |
| `truncate_bytes_unicode` | 7,218.8 | 6,039.4 | 1.27×, 2.55×, 0.97×, 2.10× |
| `tidy_bytes` | 511.8 | 791.2 | 0.30×, 0.94×, 9.38×, 0.17× |
| `tidy_bytes_unicode` | 413.1 | 402.1 | 0.56×, 1.04×, 1.00×, 2.00× |
| `tidy_bytes_repair` | 5,664.2 | 6,698.5 | 1.07×, 1.25×, 0.65×, 1.51× |
| `tidy_bytes_force` | 4,893.7 | 4,023.5 | 0.76×, 2.01×, 0.46×, 4.21× |
| `deep_stringify_keys` (control) | 6,584.4 | 7,823.5 | 0.25×, 0.63×, 1.97×, 1.42× |
| `deep_symbolize_keys` (control) | 8,423.8 | 9,446.7 | 0.75×, 1.16×, 0.50×, 1.77× |
| `issue_card` | 32,787.2 | 14,568.7 | 2.24×, 2.35×, 2.17×, 0.88× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

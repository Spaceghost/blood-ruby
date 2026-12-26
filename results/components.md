# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 12.81× | 2.48× | 2.98× |
| `pluralize` | 6.38× | 2.72× | 4.64× |
| `singularize` | 7.87× | 2.67× | 4.63× |
| `tableize` | 6.23× | 2.56× | 3.96× |
| `classify` | 5.84× | 2.60× | 4.02× |
| `dasherize` | 1.13× | — | — |
| `underscore` | 4.42× | 2.23× | 6.02× |
| `camelize` | 4.57× | 2.94× | — |
| `humanize` | 5.61× | 1.02× | 0.97× |
| `titleize` | 13.39× | 3.34× | 7.24× |
| `parameterize` | 6.20× | 2.00× | — |
| `truncate` | 1.39× | — | — |
| `remove` | 4.99× | — | — |
| `remove!` | 3.48× | — | — |
| `html_escape_once` | 2.63× | — | — |
| `truncate_words` | 38.84× | 1.97× | 4.16× |
| `truncate_words_omission` | 22.79× | 2.09× | 2.35× |
| `truncate_words_separator` | 12.33× | 0.88× | 8.09× |
| `truncate_words_long` | 13.30× | 7.25× | 9.44× |
| `truncate_bytes_no_omission` | 97.13× | 20.44× | 13.91× |
| `truncate_bytes_marker` | 5.61× | 2.19× | 1.64× |
| `truncate_bytes` | 171.81× | 26.08× | 8.58× |
| `squish` | 10.42× | 4.18× | 2.33× |
| `squish!` | 9.01× | 3.51× | 2.75× |
| `strip_heredoc` | 15.46× | 6.86× | 3.68× |
| `blank?` | 2.16× | — | — |
| `xml_name_escape` | 4.06× | — | — |
| `json_escape` | 2.56× | — | — |
| `unwrapped_html_escape` | 1.66× | — | — |
| `html_escape` | 1.18× | — | — |
| `present?` | 1.90× | — | — |
| `presence` | 1.75× | — | — |
| `indent` | 7.38× | 4.44× | 7.26× |
| `indent!` | 6.69× | 5.04× | 7.07× |
| `truncate_bytes_unicode` | 6.92× | 1.56× | 1.76× |
| `tidy_bytes` | 1.19× | — | — |
| `tidy_bytes_unicode` | 1.31× | — | — |
| `tidy_bytes_repair` | 11.89× | — | — |
| `tidy_bytes_force` | 6.15× | — | — |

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
| `pluralize` | 8,639.0 | 1,353.4 | 6.62×, 6.29×, 6.48×, 6.00× |
| `singularize` | 10,101.2 | 1,284.2 | 7.87×, 7.63×, 7.81×, 8.13× |
| `tableize` | 10,514.3 | 1,688.4 | 6.16×, 6.09×, 6.05×, 6.40× |
| `classify` | 11,777.9 | 2,016.6 | 5.95×, 5.75×, 5.84×, 5.84× |
| `dasherize` | 220.3 | 195.4 | 1.09×, 1.11×, 1.15×, 1.17× |
| `underscore` | 1,569.1 | 354.9 | 4.36×, 4.58×, 4.32×, 4.43× |
| `camelize` | 1,938.7 | 424.2 | 4.73×, 4.57×, 4.41×, 4.50× |
| `humanize` | 2,343.0 | 417.3 | 5.53×, 5.73×, 5.67×, 5.70× |
| `titleize` | 6,095.0 | 455.1 | 13.75×, 13.43×, 12.60×, 13.55× |
| `parameterize` | 2,398.1 | 386.8 | 6.07×, 6.10×, 6.31×, 6.10× |
| `truncate` | 245.2 | 176.7 | 1.37×, 1.35×, 1.41×, 1.60× |
| `remove` | 1,033.0 | 207.0 | 5.05×, 4.08×, 5.12×, 4.93× |
| `remove!` | 955.6 | 274.6 | 3.37×, 3.39×, 3.48×, 3.77× |
| `html_escape_once` | 3,846.3 | 1,462.7 | 2.66×, 2.64×, 2.60×, 2.64× |
| `truncate_words` | 7,971.0 | 205.3 | 38.67×, 39.07×, 38.72×, 38.65× |
| `truncate_words_omission` | 8,380.0 | 367.7 | 23.17×, 23.47×, 21.77×, 21.41× |
| `truncate_words_separator` | 4,273.5 | 346.5 | 12.24×, 12.21×, 12.31×, 12.76× |
| `truncate_words_long` | 13,172.4 | 990.4 | 13.15×, 13.49×, 13.23×, 13.26× |
| `truncate_bytes_no_omission` | 32,835.8 | 338.1 | 102.74×, 91.83×, 104.78×, 79.51× |
| `truncate_bytes_marker` | 2,874.5 | 512.0 | 5.49×, 5.64×, 5.31×, 5.73× |
| `truncate_bytes` | 32,400.7 | 188.6 | 177.01×, 169.87×, 169.47×, 162.09× |
| `squish` | 12,117.3 | 1,163.4 | 10.33×, 10.47×, 10.48×, 10.65× |
| `squish!` | 11,961.9 | 1,328.3 | 8.92×, 8.95×, 9.08×, 9.68× |
| `strip_heredoc` | 18,284.6 | 1,182.4 | 15.32×, 15.60×, 15.61×, 12.57× |
| `blank?` | 203.8 | 94.5 | 2.14×, 1.88×, 2.18×, 2.19× |
| `xml_name_escape` | 418.7 | 103.0 | 4.06×, 4.02×, 4.08×, 4.31× |
| `json_escape` | 4,735.3 | 1,850.5 | 2.57×, 2.56×, 2.62×, 2.53× |
| `unwrapped_html_escape` | 192.4 | 116.1 | 1.66×, 1.64×, 1.67×, 1.68× |
| `html_escape` | 464.5 | 394.9 | 1.35×, 1.18×, 1.25×, 1.12× |
| `present?` | 228.4 | 120.3 | 1.89×, 1.75×, 1.88×, 1.99× |
| `presence` | 247.9 | 142.0 | 1.74×, 1.60×, 1.71×, 1.82× |
| `indent` | 13,311.9 | 1,802.9 | 7.32×, 7.43×, 7.09×, 7.43× |
| `indent!` | 13,071.8 | 1,955.1 | 6.73×, 6.64×, 6.73×, 6.72× |
| `truncate_bytes_unicode` | 2,867.5 | 414.3 | 6.86×, 6.99×, 6.55×, 6.92× |
| `tidy_bytes` | 86.5 | 72.4 | 1.18×, 1.18×, 1.20×, 1.27× |
| `tidy_bytes_unicode` | 137.5 | 105.0 | 1.30×, 1.30×, 1.32×, 0.92× |
| `tidy_bytes_repair` | 2,659.9 | 223.7 | 11.72×, 12.22×, 11.53×, 12.06× |
| `tidy_bytes_force` | 1,342.4 | 218.2 | 6.26×, 6.06×, 6.16×, 5.07× |
| `issue_card` | 25,678.9 | 2,004.2 | 13.39×, 12.44×, 13.37×, 12.07× |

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
| `pluralize` | 9,663.4 | 3,552.0 | 2.19×, 2.95×, 3.05×, 2.55× |
| `singularize` | 11,829.7 | 4,425.3 | 2.51×, 2.69×, 2.66×, 3.05× |
| `tableize` | 11,162.1 | 4,365.8 | 2.43×, 2.65×, 2.57×, 2.50× |
| `classify` | 13,748.8 | 5,293.5 | 2.85×, 2.03×, 2.76×, 2.53× |
| `dasherize` (control) | 200.2 | 798.3 | 0.27×, 0.22×, 0.26×, 0.28× |
| `underscore` | 2,686.2 | 1,203.6 | 8.52×, 4.25×, 0.84×, 0.60× |
| `camelize` | 2,607.8 | 888.0 | 3.99×, 3.24×, 3.06×, 1.40× |
| `humanize` | 1,947.6 | 1,909.4 | 1.34×, 1.98×, 0.80×, 2.41× |
| `titleize` | 4,978.0 | 1,491.4 | 5.55×, 3.05×, 3.72×, 3.20× |
| `parameterize` | 2,291.1 | 1,145.6 | 2.25×, 2.14×, 2.17×, 1.28× |
| `truncate` (control) | 1,104.3 | 1,229.8 | 0.86×, 1.39×, 0.87×, 0.81× |
| `remove` (control) | 1,189.0 | 743.8 | 0.79×, 0.87×, 1.71×, 2.17× |
| `remove!` (control) | 1,325.1 | 1,351.3 | 0.90×, 0.76×, 0.98×, 1.01× |
| `html_escape_once` (control) | 6,252.3 | 3,324.0 | 2.27×, 1.96×, 1.45×, 1.90× |
| `truncate_words` | 3,270.4 | 1,657.3 | 1.39×, 2.01×, 2.37×, 1.89× |
| `truncate_words_omission` | 2,550.0 | 1,222.7 | 2.51×, 2.03×, 1.66×, 2.21× |
| `truncate_words_separator` | 1,324.8 | 1,499.2 | 0.92×, 1.01×, 0.24×, 1.92× |
| `truncate_words_long` | 13,256.4 | 1,827.8 | 7.90×, 6.37×, 6.80×, 8.38× |
| `truncate_bytes_no_omission` | 34,633.8 | 1,694.0 | 42.29×, 21.78×, 19.17×, 15.83× |
| `truncate_bytes_marker` | 4,235.9 | 1,931.0 | 2.63×, 2.00×, 3.06×, 1.16× |
| `truncate_bytes` | 33,891.2 | 1,299.6 | 14.20×, 31.45×, 35.61×, 24.26× |
| `squish` | 9,902.0 | 2,366.6 | 4.42×, 3.98×, 3.68×, 4.86× |
| `squish!` | 9,896.5 | 2,823.2 | 3.50×, 2.30×, 3.34×, 4.71× |
| `strip_heredoc` | 19,939.1 | 2,906.8 | 8.70×, 6.19×, 4.73×, 7.68× |
| `blank?` (control) | 253.7 | 182.0 | 1.02×, 1.59×, 1.05×, 1.20× |
| `xml_name_escape` (control) | 670.8 | 1,007.6 | 0.70×, 0.63×, 0.59×, 0.80× |
| `json_escape` (control) | 3,771.3 | 3,825.0 | 0.98×, 0.97×, 0.95×, 1.17× |
| `unwrapped_html_escape` (control) | 763.3 | 669.7 | 1.98×, 0.56×, 1.19×, 1.47× |
| `html_escape` (control) | 1,196.2 | 854.3 | 1.09×, 0.43×, 2.25×, 2.07× |
| `present?` (control) | 296.5 | 355.3 | 1.67×, 0.54×, 0.90×, 0.48× |
| `presence` (control) | 1,076.0 | 1,237.3 | 0.54×, 1.26×, 0.91×, 1.39× |
| `indent` | 15,559.6 | 3,505.0 | 3.76×, 5.48×, 3.23×, 6.92× |
| `indent!` | 14,758.4 | 2,930.4 | 5.55×, 4.76×, 3.53×, 5.71× |
| `truncate_bytes_unicode` | 4,184.6 | 2,682.4 | 1.24×, 2.08×, 1.21×, 3.58× |
| `tidy_bytes` (control) | 122.4 | 439.0 | 1.00×, 1.00×, 0.11×, 0.33× |
| `tidy_bytes_unicode` (control) | 1,061.3 | 546.7 | 0.99×, 0.29×, 3.61×, 3.10× |
| `tidy_bytes_repair` (control) | 4,648.2 | 3,989.9 | 1.29×, 0.92×, 0.89×, 1.34× |
| `tidy_bytes_force` (control) | 2,606.1 | 3,028.5 | 0.88×, 0.56×, 1.14×, 1.01× |
| `issue_card` | 13,457.2 | 5,428.3 | 2.26×, 2.90×, 2.74×, 1.82× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 18,594.9 | 4,008.1 | 4.83×, 7.49×, 5.89×, 1.35× |
| `singularize` | 18,941.8 | 4,092.4 | 3.92×, 5.70×, 5.31×, 4.63× |
| `tableize` | 24,417.7 | 6,169.0 | 4.62×, 4.17×, 4.02×, 3.90× |
| `classify` | 25,936.3 | 6,456.5 | 4.27×, 4.12×, 3.78×, 3.25× |
| `dasherize` (control) | 1,961.6 | 1,746.9 | 0.96×, 1.50×, 0.50×, 2.02× |
| `underscore` | 12,804.8 | 2,125.9 | 4.86×, 7.73×, 3.81×, 4.31× |
| `camelize` (control) | 5,922.3 | 6,060.9 | 1.10×, 0.56×, 0.88×, 2.98× |
| `humanize` | 2,505.2 | 2,571.6 | 0.94×, 0.77×, 1.05×, 5.69× |
| `titleize` | 20,810.0 | 2,874.5 | 5.79×, 10.86×, 4.03×, 9.38× |
| `parameterize` (control) | 1,952.9 | 1,667.4 | 1.09×, 1.46×, 1.23×, 3.57× |
| `truncate` (control) | 1,305.0 | 1,062.2 | 1.27×, 0.96×, 0.98×, 1.25× |
| `remove` (control) | 2,449.3 | 1,628.6 | 4.22×, 0.60×, 1.15×, 0.49× |
| `remove!` (control) | 1,566.3 | 1,430.7 | 0.86×, 0.66×, 0.87×, 1.33× |
| `html_escape_once` (control) | 6,301.6 | 5,842.4 | 0.95×, 1.49×, 0.91×, 0.76× |
| `truncate_words` | 4,211.7 | 1,012.7 | 8.93×, 3.55×, 5.93×, 2.87× |
| `truncate_words_omission` | 2,638.0 | 1,121.8 | 2.71×, 2.60×, 2.02×, 3.34× |
| `truncate_words_separator` | 4,927.3 | 608.9 | 5.16×, 7.93×, 0.94×, 15.49× |
| `truncate_words_long` | 36,883.7 | 3,906.2 | 9.23×, 8.92×, 8.84×, 10.99× |
| `truncate_bytes_no_omission` | 39,674.6 | 2,852.0 | 8.42×, 14.10×, 13.71×, 23.75× |
| `truncate_bytes_marker` | 5,996.5 | 3,662.9 | 2.12×, 1.45×, 1.16×, 2.23× |
| `truncate_bytes` | 36,732.8 | 4,282.6 | 11.10×, 7.54×, 4.10×, 9.60× |
| `squish` | 12,030.2 | 5,161.2 | 3.24×, 2.51×, 2.30×, 2.11× |
| `squish!` | 11,765.4 | 4,272.1 | 2.07×, 2.91×, 3.40×, 2.07× |
| `strip_heredoc` | 14,511.7 | 3,943.9 | 3.56×, 1.19×, 3.80×, 4.64× |
| `blank?` (control) | 241.9 | 247.1 | 1.06×, 1.00×, 0.08×, 1.31× |
| `xml_name_escape` (control) | 2,909.6 | 2,958.6 | 1.04×, 0.93×, 0.92×, 0.11× |
| `json_escape` (control) | 16,409.8 | 4,961.8 | 3.86×, 3.06×, 1.52×, 3.91× |
| `unwrapped_html_escape` (control) | 1,233.7 | 828.0 | 2.71×, 0.29×, 0.93×, 8.49× |
| `html_escape` (control) | 1,522.7 | 1,428.5 | 1.30×, 0.70×, 1.00×, 4.08× |
| `present?` (control) | 249.7 | 221.2 | 2.17×, 1.00×, 0.62×, 1.28× |
| `presence` (control) | 1,478.3 | 1,208.9 | 8.56×, 0.11×, 0.95×, 1.01× |
| `indent` | 32,877.8 | 4,529.0 | 5.99×, 6.32×, 9.71×, 13.39× |
| `indent!` | 31,539.1 | 4,462.5 | 8.48×, 4.11×, 7.44×, 7.56× |
| `truncate_bytes_unicode` | 6,004.1 | 3,401.9 | 1.61×, 1.83×, 1.52×, 3.21× |
| `tidy_bytes` (control) | 639.0 | 421.9 | 1.78×, 2.58×, 1.01×, 2.05× |
| `tidy_bytes_unicode` (control) | 606.8 | 581.1 | 2.24×, 0.28×, 1.09×, 0.89× |
| `tidy_bytes_repair` (control) | 6,410.5 | 5,041.8 | 1.50×, 1.10×, 0.90×, 1.42× |
| `tidy_bytes_force` (control) | 4,517.5 | 4,003.0 | 1.31×, 0.92×, 1.11×, 1.04× |
| `issue_card` | 44,079.8 | 14,800.4 | 2.86×, 2.45×, 2.92×, 7.16× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

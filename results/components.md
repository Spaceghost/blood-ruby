# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 11.76× | 2.77× | 2.75× |
| `pluralize` | 6.36× | 2.40× | 2.55× |
| `singularize` | 7.56× | 3.08× | 4.61× |
| `tableize` | 6.05× | 2.41× | 3.33× |
| `classify` | 5.30× | 2.30× | 2.33× |
| `dasherize` | 1.07× | — | — |
| `underscore` | 4.19× | 1.09× | 2.79× |
| `camelize` | 4.44× | 1.97× | — |
| `humanize` | 5.61× | 1.38× | 1.10× |
| `titleize` | 13.75× | 5.01× | 10.70× |
| `parameterize` | 5.56× | 1.97× | — |
| `transliterate_ascii` | 0.93× | 0.65× | 2.09× |
| `transliterate` | 2.37× | 0.92× | 0.75× |
| `transliterate_decomposed` | 2.78× | 0.90× | 0.64× |
| `transliterate_long` | 5.88× | 2.04× | 1.36× |
| `parameterize_unicode` | 2.90× | 0.80× | 0.95× |
| `parameterize_long` | 6.71× | 2.92× | 1.13× |
| `truncate` | 1.71× | — | — |
| `truncate_separator` | 1.35× | — | — |
| `truncate_unicode` | 1.98× | — | — |
| `remove` | 4.86× | — | — |
| `remove!` | 3.49× | — | — |
| `html_escape_once` | 2.72× | — | — |
| `truncate_words` | 39.25× | 3.28× | 2.50× |
| `truncate_words_omission` | 24.04× | 2.32× | 2.92× |
| `truncate_words_separator` | 12.91× | 2.42× | 2.65× |
| `truncate_words_long` | 12.85× | 8.34× | 8.07× |
| `truncate_bytes_no_omission` | 103.58× | 38.05× | 8.20× |
| `truncate_bytes_marker` | 5.72× | 3.53× | 2.21× |
| `truncate_bytes` | 151.90× | 41.87× | 11.95× |
| `squish` | 8.98× | 4.16× | 2.72× |
| `squish!` | 7.52× | 3.42× | 2.22× |
| `strip_heredoc` | 15.72× | 8.62× | 1.82× |
| `blank?` | 2.05× | 1.23× | — |
| `xml_name_escape` | 4.23× | 1.22× | 3.96× |
| `xml_name_escape_unicode` | 5.81× | 1.30× | 0.95× |
| `json_escape` | 2.49× | — | — |
| `unwrapped_html_escape` | 1.57× | — | — |
| `html_escape` | 1.12× | — | — |
| `present?` | 1.86× | 1.91× | — |
| `presence` | 1.69× | 2.81× | — |
| `indent` | 7.20× | 4.49× | 7.08× |
| `indent!` | 6.78× | 5.30× | 8.04× |
| `truncate_bytes_unicode` | 7.08× | 4.30× | 1.92× |
| `tidy_bytes` | 1.15× | 0.62× | 0.95× |
| `tidy_bytes_unicode` | 1.19× | 0.85× | 1.90× |
| `tidy_bytes_repair` | 11.45× | 3.26× | 1.35× |
| `tidy_bytes_force` | 5.90× | 2.26× | 1.29× |
| `stringify_keys` | 1.46× | — | — |
| `symbolize_keys` | 1.25× | — | — |
| `deep_dup` | 1.17× | — | — |
| `to_query` | 1.25× | — | — |
| `to_query_flat` | 1.45× | — | — |
| `to_query_namespace` | 1.38× | — | — |
| `deep_stringify_keys` | 4.67× | — | — |
| `deep_symbolize_keys` | 4.05× | — | — |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They benefit indirectly when the adapter accelerates methods they call. The `issue_card` row combines five calls to make a slug, a three-word summary, a field label and a model title. That synthetic workload excludes HTML rendering and database queries.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. We add multilingual place names and labels to 14 ASCII issue subjects. Decomposed cases use NFD, and long cases join six consecutive decomposed subjects. Input preparation is outside the timer. For nested keys, we build synthetic issue payloads from those inputs and verify the key types and insertion order at every depth. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 quotation marks with and without forced conversion. The repair ratios describe damaged input only. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,772.8 | 1,379.6 | 6.44×, 6.59×, 6.09×, 9.57× |
| `singularize` | 10,219.1 | 1,351.4 | 7.50×, 7.55×, 7.57×, 2.92× |
| `tableize` | 10,823.7 | 1,789.3 | 4.99×, 6.26×, 6.06×, 6.91× |
| `classify` | 11,792.0 | 2,225.9 | 5.69×, 4.66×, 5.63×, 5.03× |
| `dasherize` | 216.6 | 203.1 | 1.08×, 1.12×, 1.04×, 1.04× |
| `underscore` | 1,559.5 | 371.8 | 4.26×, 4.31×, 4.18×, 3.71× |
| `camelize` | 1,937.5 | 436.6 | 4.49×, 4.57×, 4.28×, 4.67× |
| `humanize` | 2,379.8 | 424.4 | 5.71×, 5.82×, 4.00×, 7.52× |
| `titleize` | 6,360.6 | 462.8 | 13.82×, 13.40×, 17.16×, 12.37× |
| `parameterize` | 2,373.1 | 426.6 | 5.79×, 5.70×, 4.13×, 5.55× |
| `transliterate_ascii` | 189.6 | 204.1 | 0.89×, 0.95×, 0.92×, 0.94× |
| `transliterate` | 10,008.3 | 4,216.8 | 2.39×, 2.56×, 2.34×, 2.79× |
| `transliterate_decomposed` | 11,388.8 | 4,093.2 | 2.84×, 2.74×, 2.83×, 3.49× |
| `transliterate_long` | 50,847.1 | 8,653.6 | 6.44×, 5.41×, 6.58×, 5.12× |
| `parameterize_unicode` | 13,719.9 | 4,725.9 | 3.01×, 2.90×, 2.72×, 2.66× |
| `parameterize_long` | 65,023.9 | 9,694.5 | 6.79×, 6.75×, 6.72×, 6.21× |
| `truncate` | 259.9 | 152.1 | 1.77×, 1.71×, 1.81×, 1.23× |
| `truncate_separator` | 394.1 | 292.5 | 1.34×, 1.34×, 1.33×, 1.59× |
| `truncate_unicode` | 907.4 | 458.5 | 1.98×, 1.47×, 1.98×, 2.11× |
| `remove` | 1,043.1 | 214.7 | 4.83×, 4.87×, 4.98×, 4.77× |
| `remove!` | 961.6 | 275.3 | 3.33×, 3.52×, 3.54×, 4.13× |
| `html_escape_once` | 4,074.4 | 1,496.3 | 2.61×, 2.74×, 2.74×, 3.04× |
| `truncate_words` | 8,192.2 | 208.7 | 36.33×, 38.47×, 40.11×, 46.97× |
| `truncate_words_omission` | 8,412.1 | 349.9 | 23.25×, 24.95×, 25.17×, 16.71× |
| `truncate_words_separator` | 4,219.9 | 326.8 | 13.41×, 13.40×, 12.75×, 9.35× |
| `truncate_words_long` | 13,348.8 | 1,039.1 | 10.63×, 13.37×, 13.00×, 20.83× |
| `truncate_bytes_no_omission` | 33,101.5 | 319.6 | 100.59×, 106.69×, 130.69×, 80.17× |
| `truncate_bytes_marker` | 2,925.6 | 511.6 | 5.92×, 5.82×, 5.25×, 6.97× |
| `truncate_bytes` | 31,966.4 | 210.4 | 176.51×, 160.86×, 158.46×, 141.35× |
| `squish` | 12,043.6 | 1,341.6 | 9.06×, 9.16×, 7.65×, 9.81× |
| `squish!` | 12,250.8 | 1,629.9 | 7.69×, 8.35×, 7.23×, 6.61× |
| `strip_heredoc` | 19,232.0 | 1,223.4 | 15.17×, 15.38×, 14.55×, 16.34× |
| `blank?` | 200.9 | 98.2 | 2.14×, 2.07×, 2.02×, 2.14× |
| `xml_name_escape` | 435.7 | 103.0 | 4.06×, 4.12×, 4.37×, 5.41× |
| `xml_name_escape_unicode` | 3,666.3 | 631.0 | 6.02×, 5.89×, 5.62×, 5.80× |
| `json_escape` | 4,915.9 | 1,976.3 | 2.67×, 2.59×, 2.31×, 2.39× |
| `unwrapped_html_escape` | 192.8 | 122.6 | 1.58×, 1.58×, 1.45×, 1.76× |
| `html_escape` | 495.5 | 441.1 | 1.20×, 1.31×, 1.05×, 1.06× |
| `present?` | 228.4 | 123.0 | 1.90×, 1.89×, 1.86×, 1.81× |
| `presence` | 249.2 | 147.8 | 1.65×, 1.78×, 1.57×, 1.87× |
| `indent` | 13,247.2 | 1,839.2 | 7.46×, 7.46×, 6.90×, 8.79× |
| `indent!` | 13,213.6 | 1,948.4 | 6.75×, 6.93×, 6.63×, 6.25× |
| `truncate_bytes_unicode` | 2,985.3 | 421.5 | 7.29×, 6.89×, 7.12×, 7.55× |
| `tidy_bytes` | 86.3 | 75.1 | 1.15×, 1.15×, 1.17×, 1.11× |
| `tidy_bytes_unicode` | 138.8 | 116.5 | 1.27×, 1.29×, 1.12×, 1.48× |
| `tidy_bytes_repair` | 2,732.7 | 238.7 | 10.98×, 11.65×, 11.26×, 17.72× |
| `tidy_bytes_force` | 1,445.5 | 245.0 | 5.84×, 5.74×, 5.35×, 6.38× |
| `stringify_keys` | 3,650.8 | 2,496.7 | 1.51×, 1.62×, 1.43×, 1.34× |
| `symbolize_keys` | 3,984.8 | 3,195.0 | 1.31×, 1.30×, 1.22×, 1.09× |
| `deep_dup` | 4,896.5 | 4,194.2 | 1.29×, 1.30×, 1.08×, 0.85× |
| `to_query` | 13,925.6 | 11,135.0 | 1.38×, 1.16×, 1.38×, 1.09× |
| `to_query_flat` | 18,025.5 | 12,419.1 | 1.45×, 1.46×, 1.45×, 1.22× |
| `to_query_namespace` | 15,305.3 | 11,053.2 | 1.40×, 1.36×, 1.39×, 1.47× |
| `deep_stringify_keys` | 7,273.8 | 1,558.5 | 4.60×, 4.62×, 4.72×, 4.46× |
| `deep_symbolize_keys` | 6,890.1 | 1,702.6 | 4.32×, 4.15×, 3.96×, 3.00× |
| `issue_card` | 25,750.0 | 2,190.2 | 13.00×, 12.59×, 10.78×, 12.34× |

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
| `transliterate_ascii` | 1.00 | 1.00 |
| `transliterate` | 18.86 | 6.57 |
| `transliterate_decomposed` | 25.86 | 6.57 |
| `transliterate_long` | 91.14 | 9.71 |
| `parameterize_unicode` | 23.86 | 7.57 |
| `parameterize_long` | 96.14 | 10.71 |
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
| `stringify_keys` | 1.00 | 1.00 |
| `symbolize_keys` | 1.00 | 1.00 |
| `deep_dup` | 13.00 | 13.00 |
| `to_query` | 60.00 | 49.00 |
| `to_query_flat` | 73.00 | 28.00 |
| `to_query_namespace` | 63.00 | 61.00 |
| `deep_stringify_keys` | 24.00 | 7.00 |
| `deep_symbolize_keys` | 24.00 | 7.00 |
| `issue_card` | 67.14 | 6.00 |

## JRuby

`jruby 10.1.3.1 (4.0.9) 2026-12-03 6335ea54ea OpenJDK 64-Bit Server VM 21.0.13.1+2-LTS on 21.0.13.1+2-LTS +indy +jit [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,909.9 | 4,128.0 | 2.63×, 1.97×, 2.07×, 2.70× |
| `singularize` | 11,773.5 | 3,821.6 | 3.85×, 2.84×, 2.98×, 3.18× |
| `tableize` | 11,316.6 | 4,693.0 | 2.37×, 2.45×, 2.52×, 1.93× |
| `classify` | 13,917.9 | 6,038.5 | 2.00×, 2.52×, 2.12×, 2.73× |
| `dasherize` (control) | 489.3 | 550.7 | 0.88×, 0.32×, 3.61×, 0.49× |
| `underscore` | 1,200.3 | 1,103.7 | 1.49×, 1.27×, 0.96×, 0.74× |
| `camelize` | 1,555.3 | 788.9 | 1.83×, 1.11×, 1.91×, 2.19× |
| `humanize` | 1,738.3 | 1,263.8 | 1.09×, 0.94×, 1.82×, 1.86× |
| `titleize` | 4,655.7 | 928.7 | 5.30×, 4.92×, 5.37×, 5.10× |
| `parameterize` | 2,076.4 | 1,053.5 | 2.00×, 1.94×, 1.92×, 2.00× |
| `transliterate_ascii` | 81.6 | 126.3 | 0.72×, 0.71×, 0.99×, 0.58× |
| `transliterate` | 9,511.9 | 10,389.0 | 0.91×, 0.82×, 0.92×, 0.96× |
| `transliterate_decomposed` | 9,828.7 | 10,889.8 | 0.89×, 0.88×, 0.95×, 0.95× |
| `transliterate_long` | 48,653.5 | 23,829.4 | 1.53×, 2.58×, 2.93×, 1.69× |
| `parameterize_unicode` | 12,801.0 | 16,025.7 | 0.78×, 0.77×, 0.84×, 0.86× |
| `parameterize_long` | 60,437.4 | 20,699.0 | 2.84×, 1.88×, 3.00×, 3.01× |
| `truncate` (control) | 143.8 | 813.8 | 0.18×, 0.29×, 0.90×, 0.12× |
| `truncate_separator` (control) | 278.0 | 325.7 | 0.73×, 0.92×, 0.75×, 1.02× |
| `truncate_unicode` (control) | 948.8 | 765.5 | 1.18×, 1.24×, 0.85×, 1.66× |
| `remove` (control) | 750.0 | 806.3 | 0.77×, 1.01×, 0.96×, 0.86× |
| `remove!` (control) | 552.0 | 676.1 | 1.54×, 0.68×, 0.69×, 0.98× |
| `html_escape_once` (control) | 2,423.7 | 2,370.7 | 1.02×, 1.00×, 1.11×, 0.98× |
| `truncate_words` | 2,638.0 | 804.9 | 1.60×, 3.16×, 3.43×, 3.41× |
| `truncate_words_omission` | 2,648.0 | 1,139.6 | 2.66×, 1.97×, 2.11×, 2.72× |
| `truncate_words_separator` | 1,259.3 | 521.1 | 2.70×, 2.29×, 2.22×, 2.12× |
| `truncate_words_long` | 14,000.9 | 1,679.4 | 6.58×, 7.84×, 7.89×, 9.19× |
| `truncate_bytes_no_omission` | 35,971.2 | 945.4 | 35.55×, 30.04×, 48.08×, 39.69× |
| `truncate_bytes_marker` | 4,312.5 | 1,220.1 | 3.13×, 2.26×, 3.82×, 3.94× |
| `truncate_bytes` | 34,609.3 | 826.7 | 39.11×, 45.72×, 44.55×, 40.96× |
| `squish` | 9,594.5 | 2,308.5 | 4.25×, 3.58×, 4.38×, 4.09× |
| `squish!` | 9,890.6 | 2,889.5 | 4.41×, 3.60×, 3.26×, 3.45× |
| `strip_heredoc` | 18,759.0 | 2,177.1 | 9.06×, 8.64×, 6.65×, 8.19× |
| `blank?` | 154.3 | 125.4 | 1.38×, 1.11×, 1.43×, 1.38× |
| `xml_name_escape` | 492.3 | 403.3 | 1.29×, 1.27×, 1.19×, 1.25× |
| `xml_name_escape_unicode` | 3,213.8 | 2,472.6 | 1.78×, 1.18×, 1.23×, 1.24× |
| `json_escape` (control) | 3,890.1 | 3,887.8 | 0.80×, 1.02×, 1.04×, 0.90× |
| `unwrapped_html_escape` (control) | 313.8 | 193.5 | 1.12×, 1.78×, 2.28×, 0.99× |
| `html_escape` (control) | 506.5 | 432.1 | 0.58×, 0.63×, 1.51×, 1.34× |
| `present?` | 197.8 | 103.3 | 2.28×, 1.74×, 3.75×, 1.59× |
| `presence` | 290.6 | 103.4 | 1.98×, 2.97×, 3.29×, 2.35× |
| `indent` | 14,146.8 | 3,148.3 | 4.39×, 4.57×, 5.89×, 4.02× |
| `indent!` | 13,975.5 | 2,636.0 | 5.71×, 4.00×, 5.96×, 4.10× |
| `truncate_bytes_unicode` | 4,191.5 | 974.9 | 4.03×, 4.37×, 4.45×, 3.17× |
| `tidy_bytes` | 77.0 | 123.4 | 0.87×, 0.86×, 0.43×, 0.98× |
| `tidy_bytes_unicode` | 270.8 | 318.1 | 0.86×, 0.86×, 0.71×, 1.02× |
| `tidy_bytes_repair` | 2,788.0 | 854.7 | 2.70×, 3.27×, 3.38×, 3.29× |
| `tidy_bytes_force` | 2,014.6 | 890.3 | 3.64×, 2.09×, 1.96×, 2.40× |
| `stringify_keys` (control) | 1,590.0 | 1,604.7 | 1.05×, 1.01×, 0.93×, 0.99× |
| `symbolize_keys` (control) | 1,983.7 | 2,064.8 | 1.01×, 1.00×, 0.91×, 0.97× |
| `deep_dup` (control) | 2,726.7 | 2,600.8 | 0.91×, 1.10×, 1.02×, 1.13× |
| `to_query` (control) | 11,616.0 | 9,808.7 | 0.97×, 0.96×, 2.41×, 1.42× |
| `to_query_flat` (control) | 14,618.6 | 15,048.7 | 0.98×, 0.96×, 1.03×, 0.92× |
| `to_query_namespace` (control) | 11,139.4 | 10,796.0 | 1.00×, 1.00×, 1.04×, 1.05× |
| `deep_stringify_keys` (control) | 3,611.3 | 3,617.1 | 0.94×, 1.04×, 1.04×, 1.02× |
| `deep_symbolize_keys` (control) | 3,908.8 | 3,871.1 | 1.12×, 0.90×, 1.01×, 1.04× |
| `issue_card` | 13,505.9 | 4,884.2 | 2.74×, 1.71×, 2.89×, 2.79× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,380.1 | 3,674.3 | 3.32×, 2.31×, 1.92×, 3.35× |
| `singularize` | 19,799.4 | 4,291.9 | 2.74×, 3.14×, 4.69×, 5.49× |
| `tableize` | 20,012.9 | 6,002.9 | 2.68×, 3.38×, 3.63×, 5.51× |
| `classify` | 17,715.9 | 7,598.4 | 2.48×, 1.97×, 2.46×, 3.01× |
| `dasherize` (control) | 1,004.1 | 1,303.6 | 0.48×, 1.20×, 0.65×, 1.47× |
| `underscore` | 8,178.5 | 2,929.5 | 3.03×, 2.23×, 2.85×, 3.76× |
| `camelize` (control) | 7,616.5 | 2,424.1 | 1.02×, 3.26×, 2.02×, 4.79× |
| `humanize` | 3,690.5 | 3,341.8 | 1.54×, 0.91×, 1.12×, 1.23× |
| `titleize` | 25,649.8 | 2,397.1 | 12.40×, 14.09×, 6.14×, 10.00× |
| `parameterize` (control) | 3,831.4 | 2,087.2 | 2.93×, 0.87×, 2.40×, 1.41× |
| `transliterate_ascii` | 169.3 | 81.0 | 0.67×, 0.83×, 0.90×, 7.53× |
| `transliterate` | 3,800.6 | 5,035.7 | 1.67×, 0.67×, 0.71×, 0.62× |
| `transliterate_decomposed` | 5,991.0 | 9,306.7 | 0.63×, 0.56×, 0.35×, 0.74× |
| `transliterate_long` | 22,798.6 | 16,769.7 | 1.27×, 1.35×, 1.29×, 2.77× |
| `parameterize_unicode` | 11,477.4 | 12,113.6 | 1.22×, 1.25×, 0.76×, 0.51× |
| `parameterize_long` | 33,315.9 | 29,575.1 | 1.08×, 1.06×, 1.15×, 1.21× |
| `truncate` (control) | 752.4 | 1,305.3 | 0.53×, 0.81×, 0.10×, 1.23× |
| `truncate_separator` (control) | 2,094.8 | 195.3 | 14.84×, 0.82×, 1.00×, 8.55× |
| `truncate_unicode` (control) | 2,195.7 | 333.1 | 13.39×, 1.40×, 0.28×, 12.77× |
| `remove` (control) | 1,716.8 | 1,334.1 | 0.98×, 2.74×, 1.09×, 1.44× |
| `remove!` (control) | 1,304.5 | 1,266.4 | 1.02×, 0.68×, 0.73×, 2.21× |
| `html_escape_once` (control) | 5,410.7 | 6,152.7 | 0.83×, 0.83×, 0.90×, 1.15× |
| `truncate_words` | 2,589.3 | 1,034.1 | 2.88×, 6.05×, 2.22×, 2.11× |
| `truncate_words_omission` | 2,862.5 | 979.5 | 2.88×, 4.72×, 3.93×, 2.45× |
| `truncate_words_separator` | 1,363.4 | 514.5 | 2.01×, 3.03×, 5.35×, 2.58× |
| `truncate_words_long` | 34,140.3 | 4,229.7 | 8.70×, 6.99×, 7.91×, 8.94× |
| `truncate_bytes_no_omission` | 41,504.1 | 5,062.7 | 6.81×, 8.10×, 8.46×, 16.39× |
| `truncate_bytes_marker` | 6,892.2 | 3,120.7 | 3.20×, 1.97×, 1.89×, 2.32× |
| `truncate_bytes` | 40,679.4 | 3,404.9 | 11.44×, 17.43×, 12.36×, 8.90× |
| `squish` | 11,492.0 | 4,221.9 | 2.42×, 3.97×, 2.75×, 2.63× |
| `squish!` | 10,914.2 | 4,911.3 | 2.73×, 2.00×, 2.25×, 1.97× |
| `strip_heredoc` | 7,895.7 | 4,349.4 | 2.22×, 1.83×, 1.69×, 1.37× |
| `blank?` (control) | 211.5 | 232.5 | 0.54×, 0.88×, 0.95×, 0.72× |
| `xml_name_escape` | 913.1 | 230.3 | 6.32×, 0.68×, 1.07×, 0.85× |
| `xml_name_escape_unicode` | 3,138.1 | 3,296.0 | 0.78×, 1.11×, 0.83×, 1.40× |
| `json_escape` (control) | 6,789.1 | 5,145.4 | 1.03×, 2.61×, 1.39×, 0.57× |
| `unwrapped_html_escape` (control) | 1,164.9 | 1,321.4 | 0.77×, 1.27×, 1.56×, 0.46× |
| `html_escape` (control) | 462.1 | 466.2 | 1.05×, 0.92×, 0.94×, 1.15× |
| `present?` (control) | 102.7 | 1,247.3 | 1.22×, 0.06×, 0.99×, 0.04× |
| `presence` (control) | 458.2 | 579.4 | 0.70×, 0.45×, 0.89×, 0.67× |
| `indent` | 32,353.2 | 4,568.7 | 6.91×, 6.75×, 8.73×, 7.11× |
| `indent!` | 33,453.3 | 4,160.9 | 7.96×, 8.20×, 7.94×, 8.95× |
| `truncate_bytes_unicode` | 5,824.2 | 3,029.1 | 2.00×, 1.74×, 2.36×, 1.91× |
| `tidy_bytes` | 508.8 | 535.4 | 0.93×, 0.89×, 0.97×, 1.03× |
| `tidy_bytes_unicode` | 338.0 | 177.9 | 1.32×, 10.12×, 0.82×, 1.29× |
| `tidy_bytes_repair` | 5,553.7 | 4,118.5 | 2.02×, 1.23×, 1.39×, 1.26× |
| `tidy_bytes_force` | 3,857.5 | 2,980.5 | 1.15×, 2.35×, 0.98×, 1.46× |
| `stringify_keys` (control) | 1,163.2 | 2,146.4 | 0.30×, 0.38×, 1.04×, 0.98× |
| `symbolize_keys` (control) | 5,089.8 | 4,812.0 | 0.99×, 1.42×, 1.04×, 1.04× |
| `deep_dup` (control) | 2,701.3 | 2,668.2 | 1.03×, 0.97×, 0.92×, 0.99× |
| `to_query` (control) | 154,782.1 | 199,507.5 | 0.77×, 0.90×, 0.80×, 0.78× |
| `to_query_flat` (control) | 155,369.1 | 140,658.6 | 1.31×, 1.01×, 1.14×, 0.90× |
| `to_query_namespace` (control) | 253,183.0 | 251,521.7 | 1.05×, 1.05×, 0.96×, 0.94× |
| `deep_stringify_keys` (control) | 6,749.6 | 5,020.7 | 1.46×, 1.17×, 3.59×, 0.21× |
| `deep_symbolize_keys` (control) | 6,569.3 | 9,781.4 | 0.99×, 0.63×, 0.69×, 0.72× |
| `issue_card` | 42,976.8 | 15,651.1 | 2.14×, 3.22×, 2.52×, 3.20× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

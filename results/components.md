# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 15.77× | 1.83× | 2.49× |
| `pluralize` | 7.72× | 2.74× | 2.47× |
| `singularize` | 8.63× | 2.87× | 5.94× |
| `tableize` | 6.48× | 1.91× | 4.31× |
| `classify` | 6.51× | 1.90× | 2.43× |
| `dasherize` | 1.05× | — | — |
| `underscore` | 4.09× | 0.99× | 3.66× |
| `camelize` | 3.66× | 2.13× | — |
| `humanize` | 6.19× | 2.02× | 0.85× |
| `titleize` | 11.72× | 5.31× | 11.56× |
| `parameterize` | 5.47× | 1.90× | — |
| `interpolate` | 2.04× | 0.89× | 1.25× |
| `interpolate_notice` | 1.73× | 1.01× | 1.00× |
| `interpolate_long` | 3.02× | 1.25× | 2.16× |
| `transliterate_ascii` | 0.81× | 1.92× | 0.66× |
| `transliterate` | 2.63× | 0.88× | 0.50× |
| `transliterate_decomposed` | 2.74× | 0.88× | 0.76× |
| `transliterate_long` | 5.77× | 1.71× | 1.40× |
| `parameterize_unicode` | 2.79× | 0.97× | 0.70× |
| `parameterize_long` | 6.63× | 1.87× | 1.06× |
| `truncate` | 1.61× | — | — |
| `truncate_separator` | 1.47× | — | — |
| `truncate_unicode` | 1.65× | — | — |
| `remove` | 5.50× | — | — |
| `remove!` | 2.51× | — | — |
| `html_escape_once` | 2.50× | — | — |
| `truncate_words` | 35.87× | 3.50× | 4.93× |
| `truncate_words_omission` | 17.14× | 2.44× | 4.33× |
| `truncate_words_separator` | 14.74× | 1.84× | 0.77× |
| `truncate_words_long` | 14.04× | 9.31× | 9.41× |
| `truncate_bytes_no_omission` | 95.73× | 27.38× | 10.19× |
| `truncate_bytes_marker` | 5.05× | 3.23× | 1.74× |
| `truncate_bytes` | 190.71× | 41.27× | 15.84× |
| `squish` | 7.41× | 3.54× | 1.82× |
| `squish!` | 10.01× | 3.84× | 2.49× |
| `strip_heredoc` | 16.90× | 8.22× | 1.57× |
| `blank?` | 2.36× | 1.71× | — |
| `xml_name_escape` | 4.37× | 0.88× | 0.28× |
| `xml_name_escape_unicode` | 7.22× | 1.55× | 0.80× |
| `json_escape` | 2.87× | — | — |
| `unwrapped_html_escape` | 1.60× | — | — |
| `html_escape` | 1.23× | — | — |
| `present?` | 1.94× | 1.31× | — |
| `presence` | 1.56× | 1.99× | — |
| `indent` | 7.11× | 4.34× | 6.18× |
| `indent!` | 6.26× | 4.77× | 7.02× |
| `truncate_bytes_unicode` | 6.97× | 3.14× | 1.36× |
| `tidy_bytes` | 1.13× | 0.38× | 1.01× |
| `tidy_bytes_unicode` | 1.21× | 0.83× | 0.87× |
| `tidy_bytes_repair` | 10.08× | 4.19× | 1.39× |
| `tidy_bytes_force` | 3.97× | 2.40× | 1.70× |
| `stringify_keys` | 1.47× | — | — |
| `symbolize_keys` | 1.05× | — | — |
| `deep_dup` | 1.34× | — | — |
| `to_query` | 1.27× | — | 2.42× |
| `to_query_flat` | 1.18× | — | 2.11× |
| `to_query_namespace` | 1.42× | — | 2.77× |
| `deep_stringify_keys` | 4.53× | — | — |
| `deep_symbolize_keys` | 4.15× | — | — |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They benefit indirectly when the adapter accelerates methods they call. The `issue_card` row combines five calls to make a slug, a three-word summary, a field label and a model title. That synthetic workload excludes HTML rendering and database queries.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. We add multilingual place names and labels to 14 ASCII issue subjects. Decomposed cases use NFD, and long cases join six consecutive decomposed subjects. Input preparation is outside the timer. The I18n cases use Redmine's English issue updates and failed-save notices. The long case repeats a joined pair with a percent escape four times and exercises repeated placeholders. For nested keys, we build synthetic issue payloads from those inputs and verify the key types and insertion order at every depth. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 quotation marks with and without forced conversion. The repair ratios describe damaged input only. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 11,370.2 | 1,472.9 | 8.64×, 7.88×, 4.23×, 7.83× |
| `singularize` | 13,204.7 | 1,530.1 | 11.74×, 7.12×, 8.24×, 7.14× |
| `tableize` | 14,364.0 | 2,217.4 | 4.80×, 7.68×, 7.36×, 6.65× |
| `classify` | 16,011.2 | 2,460.2 | 5.77×, 7.80×, 6.38×, 4.65× |
| `dasherize` | 227.4 | 215.9 | 1.08×, 1.04×, 0.76×, 1.36× |
| `underscore` | 1,677.1 | 410.4 | 4.06×, 5.79×, 3.09×, 4.03× |
| `camelize` | 2,037.8 | 556.4 | 4.73×, 1.16×, 3.65×, 3.99× |
| `humanize` | 2,776.0 | 448.7 | 5.83×, 7.52×, 4.08×, 6.41× |
| `titleize` | 7,093.9 | 605.2 | 13.59×, 9.97×, 12.86×, 12.37× |
| `parameterize` | 2,765.2 | 505.3 | 5.26×, 8.81×, 4.59×, 5.01× |
| `interpolate` | 4,989.1 | 2,451.5 | 1.97×, 1.63×, 1.36×, 2.49× |
| `interpolate_notice` | 6,345.0 | 3,663.0 | 1.45×, 2.37×, 1.41×, 1.75× |
| `interpolate_long` | 52,164.1 | 17,257.8 | 2.55×, 3.39×, 2.84×, 2.69× |
| `transliterate_ascii` | 200.2 | 246.6 | 0.95×, 0.98×, 0.45×, 0.74× |
| `transliterate` | 13,732.5 | 5,216.6 | 3.36×, 1.94×, 2.33×, 2.93× |
| `transliterate_decomposed` | 14,586.9 | 5,319.3 | 2.54×, 3.47×, 1.59×, 2.57× |
| `transliterate_long` | 60,483.2 | 10,478.8 | 6.35×, 7.24×, 5.54×, 2.46× |
| `parameterize_unicode` | 17,130.9 | 6,142.8 | 3.96×, 3.25×, 1.89×, 2.44× |
| `parameterize_long` | 83,861.9 | 12,648.5 | 6.40×, 5.61×, 7.20×, 7.50× |
| `truncate` | 298.7 | 185.1 | 2.01×, 1.78×, 0.63×, 1.26× |
| `truncate_separator` | 486.9 | 331.4 | 2.11×, 1.63×, 1.06×, 1.26× |
| `truncate_unicode` | 1,120.8 | 680.2 | 2.55×, 2.05×, 1.04×, 1.46× |
| `remove` | 1,309.5 | 237.9 | 4.51×, 5.75×, 5.59×, 5.44× |
| `remove!` | 1,026.0 | 408.9 | 2.43×, 3.65×, 2.66×, 2.23× |
| `html_escape_once` | 4,503.8 | 1,803.8 | 2.83×, 2.60×, 2.14×, 2.52× |
| `truncate_words` | 8,951.0 | 249.5 | 32.24×, 41.94×, 13.34×, 35.75× |
| `truncate_words_omission` | 9,759.9 | 569.5 | 21.92×, 29.42×, 16.66×, 10.46× |
| `truncate_words_separator` | 6,386.2 | 433.1 | 9.70×, 18.06×, 12.50×, 17.43× |
| `truncate_words_long` | 16,698.5 | 1,189.3 | 13.11×, 18.59×, 12.08×, 11.39× |
| `truncate_bytes_no_omission` | 41,348.2 | 431.9 | 87.54×, 87.25×, 99.09×, 114.59× |
| `truncate_bytes_marker` | 3,135.5 | 620.9 | 5.20×, 6.45×, 4.80×, 3.33× |
| `truncate_bytes` | 39,122.5 | 205.1 | 173.34×, 203.56×, 128.84×, 223.81× |
| `squish` | 13,476.8 | 1,819.9 | 8.92×, 7.81×, 7.09×, 9.81× |
| `squish!` | 17,459.7 | 1,744.6 | 10.95×, 11.37×, 6.79×, 9.74× |
| `strip_heredoc` | 23,381.6 | 1,383.5 | 16.04×, 16.23×, 16.04×, 19.29× |
| `blank?` | 272.5 | 115.3 | 4.30×, 2.10×, 1.97×, 0.67× |
| `xml_name_escape` | 521.8 | 119.4 | 5.39×, 3.94×, 3.60×, 4.08× |
| `xml_name_escape_unicode` | 5,058.7 | 700.6 | 5.64×, 8.06×, 4.86×, 9.32× |
| `json_escape` | 6,007.2 | 2,093.1 | 2.62×, 2.60×, 2.71×, 3.62× |
| `unwrapped_html_escape` | 226.0 | 140.9 | 1.30×, 1.85×, 1.55×, 1.68× |
| `html_escape` | 501.5 | 406.3 | 1.36×, 1.22×, 0.90×, 1.48× |
| `present?` | 249.9 | 129.0 | 1.89×, 2.00×, 1.03×, 1.88× |
| `presence` | 252.1 | 161.9 | 1.68×, 1.76×, 1.42×, 1.53× |
| `indent` | 16,996.8 | 2,389.0 | 10.02×, 5.60×, 6.15×, 8.33× |
| `indent!` | 16,342.7 | 2,611.1 | 6.50×, 8.81×, 5.73×, 6.28× |
| `truncate_bytes_unicode` | 3,325.5 | 477.0 | 8.43×, 7.65×, 4.79×, 5.68× |
| `tidy_bytes` | 91.6 | 81.1 | 1.10×, 1.25×, 0.82×, 1.14× |
| `tidy_bytes_unicode` | 146.3 | 120.5 | 1.49×, 1.13×, 1.07×, 1.18× |
| `tidy_bytes_repair` | 3,351.0 | 332.5 | 15.79×, 11.15×, 8.44×, 6.58× |
| `tidy_bytes_force` | 1,768.0 | 445.2 | 6.63×, 4.10×, 5.49×, 3.49× |
| `stringify_keys` | 4,196.3 | 2,855.4 | 1.47×, 1.47×, 1.41×, 1.47× |
| `symbolize_keys` | 4,480.4 | 4,256.9 | 1.09×, 0.93×, 1.94×, 1.04× |
| `deep_dup` | 6,266.3 | 4,661.6 | 1.26×, 1.65×, 1.03×, 1.25× |
| `to_query` | 16,597.3 | 13,067.0 | 1.37×, 1.96×, 1.24×, 1.08× |
| `to_query_flat` | 20,539.7 | 17,396.7 | 1.44×, 1.04×, 1.23×, 1.33× |
| `to_query_namespace` | 20,925.3 | 14,716.1 | 1.89×, 1.48×, 1.05×, 1.43× |
| `deep_stringify_keys` | 7,737.4 | 1,707.3 | 4.82×, 4.38×, 3.61×, 4.69× |
| `deep_symbolize_keys` | 8,130.7 | 1,959.0 | 5.65×, 4.79×, 2.94×, 3.66× |
| `issue_card` | 36,386.8 | 2,307.6 | 17.68×, 16.23×, 9.18×, 18.14× |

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
| `interpolate` | 13.00 | 3.00 |
| `interpolate_notice` | 17.00 | 4.00 |
| `interpolate_long` | 114.00 | 18.00 |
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
| `pluralize` | 12,347.7 | 4,510.5 | 2.93×, 2.18×, 2.79×, 2.63× |
| `singularize` | 13,738.2 | 4,783.7 | 2.61×, 3.03×, 3.10×, 2.71× |
| `tableize` | 13,584.9 | 7,126.4 | 2.22×, 0.90×, 3.02×, 1.53× |
| `classify` | 16,563.9 | 8,725.5 | 2.18×, 1.79×, 1.79×, 2.09× |
| `dasherize` (control) | 368.9 | 1,093.1 | 1.39×, 0.54×, 0.62×, 0.19× |
| `underscore` | 1,701.9 | 1,710.7 | 0.78×, 0.72×, 1.35×, 2.19× |
| `camelize` | 2,116.6 | 995.3 | 1.28×, 3.15×, 1.58×, 4.09× |
| `humanize` | 2,203.0 | 1,088.0 | 1.42×, 1.78×, 2.88×, 1.51× |
| `titleize` | 6,358.7 | 1,196.4 | 5.94×, 6.24×, 6.11×, 3.21× |
| `parameterize` | 2,650.6 | 1,395.2 | 1.15×, 2.51×, 2.59×, 1.50× |
| `interpolate` | 4,185.9 | 4,681.3 | 1.24×, 0.78×, 2.62×, 0.66× |
| `interpolate_notice` | 5,518.7 | 5,486.4 | 1.18×, 0.75×, 1.18×, 0.69× |
| `interpolate_long` | 41,125.9 | 32,815.2 | 1.53×, 1.14×, 1.80×, 1.02× |
| `transliterate_ascii` | 238.0 | 124.1 | 0.92×, 2.16×, 0.53×, 4.57× |
| `transliterate` | 12,654.5 | 14,421.7 | 1.09×, 0.73×, 0.79×, 0.84× |
| `transliterate_decomposed` | 12,066.5 | 13,700.5 | 0.98×, 0.84×, 0.87×, 0.78× |
| `transliterate_long` | 56,971.2 | 33,352.4 | 1.40×, 2.10×, 2.04×, 1.52× |
| `parameterize_unicode` | 15,728.9 | 16,284.5 | 1.31×, 0.73×, 1.18×, 0.84× |
| `parameterize_long` | 73,792.3 | 39,463.3 | 1.43×, 2.04×, 1.84×, 2.30× |
| `truncate` (control) | 290.5 | 793.8 | 0.81×, 0.61×, 0.51×, 0.21× |
| `truncate_separator` (control) | 584.0 | 617.6 | 2.06×, 0.61×, 0.30×, 0.52× |
| `truncate_unicode` (control) | 907.7 | 1,179.9 | 1.07×, 1.01×, 1.02×, 0.53× |
| `remove` (control) | 1,408.2 | 1,522.0 | 1.04×, 0.96×, 1.31×, 0.38× |
| `remove!` (control) | 972.7 | 959.0 | 0.88×, 0.98×, 1.08×, 3.03× |
| `html_escape_once` (control) | 2,955.5 | 2,559.5 | 1.30×, 1.17×, 1.02×, 1.04× |
| `truncate_words` | 3,007.8 | 859.5 | 3.87×, 2.64×, 3.71×, 3.30× |
| `truncate_words_omission` | 3,428.7 | 1,403.4 | 2.71×, 2.33×, 1.23×, 2.75× |
| `truncate_words_separator` | 1,388.7 | 753.8 | 1.25×, 2.06×, 2.83×, 1.54× |
| `truncate_words_long` | 18,491.8 | 1,985.3 | 9.18×, 9.72×, 9.44×, 8.72× |
| `truncate_bytes_no_omission` | 41,703.8 | 1,523.2 | 42.30×, 22.53×, 40.88×, 19.26× |
| `truncate_bytes_marker` | 4,943.9 | 1,530.2 | 1.81×, 3.09×, 3.53×, 3.39× |
| `truncate_bytes` | 45,936.1 | 1,113.1 | 38.30×, 32.18×, 61.63×, 34.05× |
| `squish` | 11,882.4 | 3,354.6 | 3.63×, 3.86×, 4.28×, 2.39× |
| `squish!` | 12,954.4 | 3,374.4 | 4.75×, 2.17×, 3.92×, 3.20× |
| `strip_heredoc` | 24,450.7 | 2,974.9 | 10.60×, 7.62×, 9.10×, 6.57× |
| `blank?` | 423.8 | 248.3 | 1.39×, 2.10×, 2.29×, 1.50× |
| `xml_name_escape` | 607.3 | 691.4 | 1.46×, 0.64×, 1.60×, 0.92× |
| `xml_name_escape_unicode` | 3,495.6 | 2,261.4 | 1.37×, 2.24×, 1.70×, 1.07× |
| `json_escape` (control) | 4,711.4 | 5,104.8 | 1.03×, 1.55×, 0.95×, 0.73× |
| `unwrapped_html_escape` (control) | 214.3 | 311.9 | 0.11×, 0.96×, 1.90×, 0.74× |
| `html_escape` (control) | 651.1 | 672.3 | 1.63×, 0.84×, 0.99×, 0.53× |
| `present?` | 327.5 | 249.5 | 1.19×, 1.25×, 3.38×, 0.71× |
| `presence` | 395.7 | 198.5 | 3.66×, 1.24×, 3.67×, 2.00× |
| `indent` | 21,349.2 | 4,918.3 | 3.62×, 4.84×, 5.63×, 3.26× |
| `indent!` | 19,321.1 | 4,048.2 | 7.36×, 3.77×, 6.41×, 4.12× |
| `truncate_bytes_unicode` | 4,759.9 | 1,516.2 | 2.89×, 3.90×, 2.70×, 3.77× |
| `tidy_bytes` | 296.8 | 777.1 | 0.45×, 0.08×, 0.59×, 1.00× |
| `tidy_bytes_unicode` | 135.5 | 163.0 | 2.63×, 0.85×, 0.89×, 0.33× |
| `tidy_bytes_repair` | 4,065.1 | 970.2 | 4.63×, 2.53×, 3.85×, 3.33× |
| `tidy_bytes_force` | 2,244.1 | 933.8 | 2.44×, 2.30×, 2.36×, 0.53× |
| `stringify_keys` (control) | 1,921.2 | 2,088.0 | 1.12×, 0.42×, 1.19×, 0.68× |
| `symbolize_keys` (control) | 2,501.1 | 2,691.1 | 0.83×, 0.89×, 1.50×, 0.97× |
| `deep_dup` (control) | 3,113.9 | 3,310.1 | 0.78×, 1.22×, 1.32×, 0.82× |
| `to_query` (control) | 22,730.2 | 43,938.2 | 0.68×, 0.19×, 0.85×, 0.90× |
| `to_query_flat` (control) | 17,584.5 | 18,266.1 | 0.91×, 1.03×, 0.94×, 0.81× |
| `to_query_namespace` (control) | 14,187.6 | 13,744.5 | 0.96×, 0.95×, 1.27×, 0.87× |
| `deep_stringify_keys` (control) | 4,677.2 | 4,919.0 | 0.99×, 1.15×, 0.91×, 0.81× |
| `deep_symbolize_keys` (control) | 5,922.9 | 4,735.5 | 1.30×, 1.21×, 1.27×, 0.82× |
| `issue_card` | 17,359.3 | 9,482.5 | 2.51×, 1.54×, 1.95×, 2.76× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 13,303.2 | 5,384.9 | 5.26×, 2.58×, 1.00×, 2.37× |
| `singularize` | 32,201.2 | 5,419.1 | 3.08×, 2.73×, 7.07×, 7.48× |
| `tableize` | 33,722.9 | 7,829.0 | 4.07×, 2.34×, 6.05×, 7.02× |
| `classify` | 27,091.1 | 11,130.0 | 3.38×, 1.93×, 2.68×, 1.96× |
| `dasherize` (control) | 1,976.7 | 1,396.2 | 2.19×, 4.32×, 0.80×, 0.51× |
| `underscore` | 10,912.3 | 2,982.6 | 2.57×, 2.15×, 1.36×, 7.65× |
| `camelize` (control) | 14,009.7 | 3,511.2 | 2.24×, 1.33×, 3.62×, 5.76× |
| `humanize` | 4,459.2 | 5,262.5 | 1.48×, 1.37×, 2.22×, 0.51× |
| `titleize` | 41,134.1 | 3,557.5 | 10.21×, 10.85×, 8.91×, 14.88× |
| `parameterize` (control) | 2,899.9 | 5,990.2 | 1.05×, 0.07×, 1.10×, 0.56× |
| `interpolate` | 15,365.4 | 12,286.5 | 3.62×, 1.11×, 1.97×, 0.49× |
| `interpolate_notice` | 8,751.6 | 8,772.2 | 1.28×, 0.48×, 0.96×, 0.86× |
| `interpolate_long` | 38,532.1 | 17,849.1 | 1.06×, 1.91×, 2.43×, 3.97× |
| `transliterate_ascii` | 167.7 | 255.4 | 0.08×, 0.54×, 37.87×, 1.20× |
| `transliterate` | 6,232.6 | 12,394.1 | 0.62×, 0.51×, 0.85×, 0.20× |
| `transliterate_decomposed` | 8,392.4 | 11,107.4 | 0.81×, 0.42×, 1.57×, 0.51× |
| `transliterate_long` | 29,189.2 | 20,822.8 | 1.61×, 1.32×, 1.50×, 1.36× |
| `parameterize_unicode` | 9,113.5 | 12,939.2 | 1.84×, 0.59×, 0.81×, 0.51× |
| `parameterize_long` | 49,048.2 | 46,331.0 | 1.44×, 1.20×, 1.20×, 0.80× |
| `truncate` (control) | 1,626.4 | 821.1 | 6.93×, 0.48×, 1.48×, 1.01× |
| `truncate_separator` (control) | 2,381.2 | 1,605.3 | 0.11×, 2.65×, 1.78×, 2.44× |
| `truncate_unicode` (control) | 3,322.5 | 2,937.5 | 0.06×, 1.93×, 1.35×, 2.32× |
| `remove` (control) | 1,498.7 | 1,887.8 | 1.31×, 0.67×, 2.78×, 0.55× |
| `remove!` (control) | 2,468.2 | 1,475.5 | 1.32×, 0.96×, 2.32×, 1.77× |
| `html_escape_once` (control) | 6,513.5 | 13,259.6 | 0.51×, 0.87×, 0.41×, 0.71× |
| `truncate_words` | 4,748.5 | 964.1 | 4.40×, 2.58×, 5.40×, 4.01× |
| `truncate_words_omission` | 5,016.3 | 1,159.2 | 3.13×, 11.01×, 2.74×, 4.35× |
| `truncate_words_separator` | 3,669.6 | 4,745.3 | 11.63×, 0.16×, 3.83×, 0.78× |
| `truncate_words_long` | 41,542.7 | 4,416.1 | 5.62×, 8.91×, 8.99×, 15.20× |
| `truncate_bytes_no_omission` | 46,400.8 | 4,553.9 | 19.18×, 11.09×, 9.34×, 3.15× |
| `truncate_bytes_marker` | 7,621.6 | 4,380.7 | 2.53×, 1.73×, 1.37×, 2.01× |
| `truncate_bytes` | 54,210.5 | 3,423.1 | 15.40×, 18.34×, 15.69×, 12.22× |
| `squish` | 17,008.7 | 9,368.4 | 2.36×, 3.28×, 1.26×, 1.26× |
| `squish!` | 14,659.9 | 5,886.3 | 3.47×, 2.35×, 2.26×, 2.30× |
| `strip_heredoc` | 12,369.5 | 7,854.4 | 1.91×, 2.04×, 0.86×, 2.40× |
| `blank?` (control) | 273.2 | 617.5 | 0.99×, 0.55×, 1.04×, 0.21× |
| `xml_name_escape` | 327.4 | 1,154.9 | 1.76×, 0.07×, 8.36×, 0.11× |
| `xml_name_escape_unicode` | 3,560.0 | 4,476.4 | 1.10×, 0.71×, 0.63×, 0.89× |
| `json_escape` (control) | 8,355.1 | 11,129.9 | 3.38×, 1.89×, 0.18×, 0.36× |
| `unwrapped_html_escape` (control) | 514.4 | 770.9 | 0.17×, 0.82×, 1.17×, 0.81× |
| `html_escape` (control) | 1,187.4 | 735.1 | 2.34×, 1.61×, 0.50×, 1.31× |
| `present?` (control) | 343.7 | 164.9 | 1.39×, 3.59×, 1.08×, 10.66× |
| `presence` (control) | 353.6 | 1,301.4 | 0.56×, 1.03×, 0.09×, 0.42× |
| `indent` | 39,610.6 | 6,412.7 | 6.99×, 5.49×, 5.59×, 5.16× |
| `indent!` | 38,752.3 | 5,518.8 | 6.14×, 8.13×, 5.42×, 8.85× |
| `truncate_bytes_unicode` | 6,832.0 | 5,015.5 | 2.85×, 1.54×, 0.89×, 1.19× |
| `tidy_bytes` | 574.2 | 566.2 | 1.15×, 0.37×, 0.93×, 2.49× |
| `tidy_bytes_unicode` | 417.2 | 478.4 | 0.93×, 1.23×, 0.63×, 0.25× |
| `tidy_bytes_repair` | 7,885.7 | 5,686.3 | 1.64×, 1.84×, 1.41×, 0.84× |
| `tidy_bytes_force` | 6,333.3 | 3,718.3 | 1.78×, 2.37×, 1.68×, 0.94× |
| `stringify_keys` (control) | 2,227.5 | 1,721.8 | 0.95×, 2.33×, 0.69×, 2.07× |
| `symbolize_keys` (control) | 6,497.6 | 5,852.9 | 1.26×, 0.99×, 0.67×, 1.49× |
| `deep_dup` (control) | 3,987.3 | 4,102.4 | 1.00×, 1.29×, 0.35×, 1.34× |
| `to_query` | 250,111.8 | 103,374.2 | 2.97×, 1.55×, 2.08×, 1.58× |
| `to_query_flat` | 220,704.5 | 104,650.4 | 2.58×, 1.93×, 2.19×, 1.85× |
| `to_query_namespace` | 322,248.8 | 116,247.5 | 3.58×, 3.75×, 3.38×, 2.11× |
| `deep_stringify_keys` (control) | 11,395.1 | 8,704.9 | 1.50×, 1.57×, 2.52×, 0.41× |
| `deep_symbolize_keys` (control) | 13,230.4 | 8,304.0 | 1.22×, 2.62×, 0.89×, 1.07× |
| `issue_card` | 52,524.0 | 21,095.9 | 3.69×, 1.87×, 3.51×, 2.40× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

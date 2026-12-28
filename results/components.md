# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

## Formatting one issue card

We used 14 Redmine issue titles. Each time covers five string calls together. They make a URL slug, a three-word preview, a field label and a model title. These timings exclude HTML rendering and database queries.

```ruby
[title.parameterize, title.truncate_words(3), field.humanize, model.camelize.titleize]
```

| Engine | Rails (µs) | Rails + gem (µs) | Speedup | Pairs faster |
| --- | ---: | ---: | ---: | ---: |
| CRuby | 31.52 | 2.20 | 14.29× | 4 of 4 |
| JRuby | 12.97 | 5.32 | 2.44× | 4 of 4 |
| TruffleRuby | 48.47 | 17.80 | 2.72× | 4 of 4 |

## Speedup by operation

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 14.29× | 2.44× | 2.72× |
| `pluralize` | 6.93× | 2.22× | 1.95× |
| `singularize` | 8.17× | 2.99× | 4.21× |
| `tableize` | 7.53× | 2.02× | 3.96× |
| `classify` | 6.25× | 2.11× | 2.06× |
| `dasherize` | 1.20× | — | — |
| `underscore` | 4.55× | 1.48× | 3.22× |
| `camelize` | 5.20× | 2.44× | — |
| `humanize` | 6.65× | 1.77× | 0.98× |
| `titleize` | 16.23× | 5.18× | 9.25× |
| `parameterize` | 5.80× | 1.82× | — |
| `interpolate` | 2.25× | 1.08× | 0.95× |
| `interpolate_notice` | 2.09× | 0.94× | 0.77× |
| `interpolate_long` | 3.24× | 1.35× | 1.82× |
| `transliterate_ascii` | 1.24× | 0.72× | 1.06× |
| `transliterate` | 2.87× | 0.99× | 0.83× |
| `transliterate_decomposed` | 3.38× | 0.96× | 0.81× |
| `transliterate_long` | 6.15× | 1.82× | 1.28× |
| `parameterize_unicode` | 2.65× | 0.88× | 0.79× |
| `parameterize_long` | 7.73× | 2.01× | 1.52× |
| `truncate` | 1.73× | — | — |
| `truncate_separator` | 1.70× | — | — |
| `truncate_unicode` | 1.63× | — | — |
| `remove` | 4.21× | — | — |
| `remove!` | 3.47× | — | — |
| `html_escape_once` | 2.60× | — | — |
| `truncate_words` | 44.66× | 3.37× | 3.88× |
| `truncate_words_omission` | 23.81× | 2.23× | 4.94× |
| `truncate_words_separator` | 15.66× | 2.00× | 5.74× |
| `truncate_words_long` | 14.50× | 7.22× | 8.59× |
| `truncate_bytes_no_omission` | 140.43× | 34.35× | 11.12× |
| `truncate_bytes_marker` | 5.92× | 3.73× | 2.01× |
| `truncate_bytes` | 185.11× | 30.93× | 15.41× |
| `squish` | 10.05× | 3.64× | 2.31× |
| `squish!` | 7.30× | 4.39× | 2.36× |
| `strip_heredoc` | 16.68× | 7.90× | 2.08× |
| `blank?` | 2.16× | 1.40× | — |
| `xml_name_escape` | 6.11× | 1.22× | 3.51× |
| `xml_name_escape_unicode` | 7.12× | 1.36× | 0.76× |
| `json_escape` | 3.96× | — | — |
| `unwrapped_html_escape` | 1.79× | — | — |
| `html_escape` | 1.23× | — | — |
| `present?` | 2.17× | 1.42× | — |
| `presence` | 1.82× | 2.29× | — |
| `indent` | 9.74× | 4.78× | 7.70× |
| `indent!` | 8.52× | 5.83× | 7.05× |
| `truncate_bytes_unicode` | 8.21× | 3.15× | 1.98× |
| `tidy_bytes` | 1.17× | 1.19× | 0.95× |
| `tidy_bytes_unicode` | 1.70× | 0.74× | 0.65× |
| `tidy_bytes_repair` | 12.46× | 4.43× | 1.66× |
| `tidy_bytes_force` | 6.73× | 2.03× | 1.59× |
| `stringify_keys` | 1.61× | — | — |
| `symbolize_keys` | 1.78× | — | — |
| `deep_dup` | 1.30× | — | — |
| `to_query` | 0.86× | — | 2.17× |
| `to_query_flat` | 2.02× | — | 1.73× |
| `to_query_namespace` | 1.39× | — | 3.66× |
| `deep_stringify_keys` | 5.04× | — | — |
| `deep_symbolize_keys` | 4.17× | — | — |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They can benefit indirectly when the adapter accelerates methods they call.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. We add multilingual place names and labels to 14 ASCII issue subjects. Decomposed cases use NFD, and long cases join six consecutive decomposed subjects. Input preparation is outside the timer. The I18n cases use Redmine's English issue updates and failed-save notices. The long case repeats a joined pair with a percent escape four times and exercises repeated placeholders. For nested keys, we build synthetic issue payloads from those inputs and verify the key types and insertion order at every depth. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 quotation marks with and without forced conversion. The repair ratios describe damaged input only. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-2` with at least 16,000 warmup calls per workload.

| Operation | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 10,373.5 | 1,497.9 | 6.49×, 5.85×, 8.14×, 5.96× |
| `singularize` | 11,806.9 | 1,444.6 | 7.43×, 8.06×, 7.90×, 8.56× |
| `tableize` | 14,514.8 | 1,927.6 | 5.76×, 8.32×, 8.36×, 7.04× |
| `classify` | 14,075.2 | 2,253.3 | 5.63×, 6.53×, 8.09×, 5.74× |
| `dasherize` | 236.4 | 196.7 | 1.66×, 1.19×, 1.22×, 1.09× |
| `underscore` | 1,743.6 | 382.9 | 4.67×, 4.81×, 4.51×, 4.59× |
| `camelize` | 2,333.0 | 448.7 | 5.34×, 5.38×, 10.11×, 4.89× |
| `humanize` | 3,229.5 | 485.5 | 4.93×, 8.10×, 5.86×, 8.48× |
| `titleize` | 7,738.0 | 476.9 | 18.82×, 15.00×, 10.54×, 18.32× |
| `parameterize` | 2,562.6 | 442.0 | 5.66×, 5.30×, 6.21×, 6.70× |
| `interpolate` | 5,368.2 | 2,381.0 | 2.00×, 2.11×, 2.30×, 6.66× |
| `interpolate_notice` | 5,840.1 | 2,797.6 | 1.95×, 1.08×, 2.22×, 2.34× |
| `interpolate_long` | 51,633.1 | 15,955.1 | 2.87×, 3.08×, 2.80×, 4.29× |
| `transliterate_ascii` | 198.3 | 160.5 | 1.37×, 0.37×, 1.18×, 1.23× |
| `transliterate` | 12,268.9 | 4,274.1 | 2.57×, 2.69×, 3.22×, 3.05× |
| `transliterate_decomposed` | 16,195.1 | 4,787.3 | 2.47×, 8.12×, 3.14×, 3.75× |
| `transliterate_long` | 53,570.2 | 8,717.0 | 6.09×, 5.28×, 6.35×, 5.89× |
| `parameterize_unicode` | 14,761.1 | 5,563.5 | 2.61×, 3.56×, 2.70×, 1.99× |
| `parameterize_long` | 78,995.4 | 10,213.6 | 7.42×, 7.99×, 6.83×, 11.46× |
| `truncate` | 270.6 | 156.7 | 1.85×, 1.78×, 1.41×, 1.70× |
| `truncate_separator` | 489.6 | 287.4 | 1.37×, 1.79×, 1.47×, 1.63× |
| `truncate_unicode` | 930.0 | 570.1 | 1.44×, 2.13×, 2.19×, 1.70× |
| `remove` | 1,079.8 | 256.7 | 4.94×, 3.29×, 3.76×, 4.60× |
| `remove!` | 1,001.7 | 288.4 | 3.35×, 4.67×, 3.50×, 3.52× |
| `html_escape_once` | 4,192.3 | 1,609.6 | 2.65×, 3.46×, 2.38×, 2.48× |
| `truncate_words` | 9,526.0 | 213.3 | 40.70×, 43.74×, 69.32×, 43.62× |
| `truncate_words_omission` | 10,455.4 | 439.1 | 22.04×, 27.17×, 9.10×, 20.37× |
| `truncate_words_separator` | 6,299.8 | 402.2 | 11.94×, 14.26×, 8.64×, 18.48× |
| `truncate_words_long` | 15,225.0 | 1,050.2 | 13.38×, 26.00×, 13.83×, 15.18× |
| `truncate_bytes_no_omission` | 46,365.1 | 330.2 | 121.33×, 101.55×, 144.66×, 136.58× |
| `truncate_bytes_marker` | 3,077.5 | 519.7 | 8.22×, 4.66×, 5.47×, 6.03× |
| `truncate_bytes` | 34,463.1 | 186.2 | 178.27×, 114.44×, 192.04×, 178.12× |
| `squish` | 14,642.3 | 1,457.3 | 9.15×, 10.55×, 9.52×, 9.46× |
| `squish!` | 13,152.1 | 1,801.6 | 7.71×, 7.11×, 7.49×, 7.63× |
| `strip_heredoc` | 20,674.0 | 1,239.5 | 17.49×, 15.96×, 31.08×, 12.20× |
| `blank?` | 216.8 | 100.4 | 2.08×, 2.11×, 1.16×, 2.21× |
| `xml_name_escape` | 656.6 | 107.5 | 4.07×, 7.67×, 10.67×, 4.47× |
| `xml_name_escape_unicode` | 4,697.1 | 659.4 | 6.07×, 7.90×, 6.24×, 10.34× |
| `json_escape` | 7,766.4 | 1,960.6 | 2.84×, 5.15×, 2.91×, 3.48× |
| `unwrapped_html_escape` | 234.8 | 131.0 | 1.43×, 0.59×, 2.19×, 2.13× |
| `html_escape` | 497.6 | 403.8 | 1.19×, 1.04×, 1.15×, 3.32× |
| `present?` | 289.5 | 133.7 | 2.58×, 1.36×, 2.72×, 1.85× |
| `presence` | 260.7 | 143.5 | 1.70×, 2.19×, 1.77×, 1.92× |
| `indent` | 15,744.9 | 1,616.2 | 10.27×, 9.25×, 9.16×, 20.59× |
| `indent!` | 15,075.7 | 1,770.0 | 8.18×, 8.33×, 8.05×, 8.98× |
| `truncate_bytes_unicode` | 3,553.4 | 432.8 | 6.85×, 8.57×, 8.82×, 7.70× |
| `tidy_bytes` | 88.2 | 75.6 | 1.13×, 1.08×, 1.17×, 1.37× |
| `tidy_bytes_unicode` | 187.3 | 109.9 | 0.96×, 2.07×, 2.86×, 1.34× |
| `tidy_bytes_repair` | 3,227.6 | 259.0 | 10.21×, 12.12×, 14.13×, 7.92× |
| `tidy_bytes_force` | 1,694.2 | 251.6 | 5.91×, 5.60×, 7.20×, 6.26× |
| `stringify_keys` | 3,912.0 | 2,430.8 | 1.48×, 1.76×, 1.53×, 1.52× |
| `symbolize_keys` | 5,759.3 | 3,239.9 | 1.32×, 2.94×, 2.09×, 1.45× |
| `deep_dup` | 5,464.7 | 4,188.4 | 1.25×, 1.43×, 1.43×, 1.02× |
| `to_query` | 14,832.5 | 17,253.3 | 1.64×, 0.31×, 0.67×, 1.15× |
| `to_query_flat` | 26,819.6 | 13,304.1 | 1.55×, 1.58×, 4.13×, 2.18× |
| `to_query_namespace` | 17,545.4 | 12,659.7 | 1.20×, 1.37×, 1.52×, 1.49× |
| `deep_stringify_keys` | 7,911.2 | 1,569.3 | 4.54×, 4.88×, 5.85×, 4.64× |
| `deep_symbolize_keys` | 7,239.7 | 1,736.6 | 4.13×, 5.37×, 4.40×, 3.95× |
| `issue_card` | 31,515.1 | 2,204.6 | 15.72×, 12.04×, 12.48×, 19.62× |

### CRuby allocations per operation

We divide the change in `GC.stat(:total_allocated_objects)` by the number of calls. This includes the common benchmark loop. Ruby's counter excludes memory directly allocated outside the Ruby heap.

| Operation | Stock | Adapter |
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

CPU affinity `1-2` with at least 100,000 warmup calls per workload.

| Operation | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 10,202.0 | 4,591.7 | 2.46×, 1.98×, 2.36×, 2.89× |
| `singularize` | 13,448.6 | 4,491.1 | 2.82×, 2.98×, 3.07×, 2.81× |
| `tableize` | 11,396.3 | 5,650.7 | 1.93×, 1.90×, 2.16×, 2.15× |
| `classify` | 14,038.9 | 6,644.4 | 2.91×, 2.10×, 2.03×, 1.98× |
| `dasherize` (control) | 439.6 | 446.0 | 0.98×, 0.99×, 0.95×, 0.80× |
| `underscore` | 1,407.1 | 951.5 | 1.76×, 0.71×, 1.21×, 3.75× |
| `camelize` | 1,900.4 | 778.9 | 2.29×, 8.62×, 1.76×, 2.30× |
| `humanize` | 1,746.7 | 986.9 | 1.04×, 1.87×, 1.80×, 1.76× |
| `titleize` | 4,890.5 | 943.2 | 3.01×, 5.88×, 5.10×, 4.63× |
| `parameterize` | 2,197.2 | 1,204.9 | 1.10×, 1.71×, 2.09×, 1.99× |
| `interpolate` | 3,580.8 | 3,309.1 | 0.98×, 1.13×, 1.05×, 0.97× |
| `interpolate_notice` | 4,248.3 | 4,520.7 | 0.97×, 0.96×, 0.91×, 0.98× |
| `interpolate_long` | 34,528.8 | 25,562.7 | 1.45×, 1.35×, 1.16×, 1.39× |
| `transliterate_ascii` | 74.9 | 104.0 | 23.28×, 0.72×, 0.72×, 0.65× |
| `transliterate` | 10,859.6 | 10,982.7 | 1.10×, 1.12×, 0.93×, 0.88× |
| `transliterate_decomposed` | 10,750.3 | 11,239.0 | 0.86×, 0.85×, 1.06×, 0.95× |
| `transliterate_long` | 46,516.2 | 25,558.2 | 1.76×, 2.15×, 1.57×, 2.62× |
| `parameterize_unicode` | 12,873.4 | 14,692.2 | 0.95×, 0.75×, 0.90×, 0.92× |
| `parameterize_long` | 65,801.9 | 32,663.3 | 2.12×, 2.29×, 1.65×, 2.29× |
| `truncate` (control) | 422.1 | 694.5 | 1.44×, 2.12×, 0.95×, 0.13× |
| `truncate_separator` (control) | 310.6 | 545.9 | 0.76×, 0.92×, 0.19×, 1.13× |
| `truncate_unicode` (control) | 849.2 | 746.8 | 1.27×, 0.91×, 0.97×, 1.02× |
| `remove` (control) | 1,046.7 | 853.4 | 4.42×, 0.99×, 1.33×, 1.15× |
| `remove!` (control) | 604.9 | 1,300.1 | 0.35×, 0.65×, 1.04×, 0.60× |
| `html_escape_once` (control) | 2,181.8 | 2,253.5 | 0.90×, 0.99×, 0.94×, 1.06× |
| `truncate_words` | 2,570.6 | 763.3 | 2.94×, 3.21×, 3.83×, 3.14× |
| `truncate_words_omission` | 2,506.6 | 1,122.0 | 2.47×, 2.48×, 0.96×, 2.47× |
| `truncate_words_separator` | 1,271.6 | 636.5 | 1.71×, 1.77×, 2.65×, 2.27× |
| `truncate_words_long` | 13,097.6 | 1,813.2 | 8.02×, 8.82×, 6.07×, 7.04× |
| `truncate_bytes_no_omission` | 36,028.2 | 1,048.7 | 31.15×, 32.76×, 40.76×, 34.83× |
| `truncate_bytes_marker` | 4,493.7 | 1,203.9 | 3.11×, 3.70×, 3.81×, 3.66× |
| `truncate_bytes` | 34,923.5 | 1,129.2 | 45.37×, 21.49×, 24.52×, 41.77× |
| `squish` | 10,413.9 | 2,862.8 | 4.23×, 4.05×, 3.61×, 3.10× |
| `squish!` | 9,879.2 | 2,248.7 | 4.49×, 3.18×, 5.09×, 3.86× |
| `strip_heredoc` | 20,113.1 | 2,546.1 | 9.98×, 7.23×, 9.92×, 6.56× |
| `blank?` | 251.4 | 179.2 | 1.12×, 2.37×, 2.04×, 1.68× |
| `xml_name_escape` | 489.6 | 402.6 | 1.96×, 1.24×, 1.26×, 1.17× |
| `xml_name_escape_unicode` | 2,839.0 | 2,094.1 | 1.22×, 1.19×, 1.66×, 1.47× |
| `json_escape` (control) | 4,054.8 | 3,818.9 | 1.11×, 0.79×, 0.96×, 1.03× |
| `unwrapped_html_escape` (control) | 181.6 | 228.0 | 0.83×, 0.98×, 0.63×, 0.91× |
| `html_escape` (control) | 353.4 | 330.4 | 1.33×, 1.01×, 0.95×, 1.14× |
| `present?` | 153.4 | 108.0 | 14.61×, 1.40×, 1.76×, 1.42× |
| `presence` | 292.8 | 127.7 | 2.07×, 5.31×, 0.74×, 3.16× |
| `indent` | 15,237.4 | 3,184.9 | 4.58×, 4.83×, 6.54×, 4.22× |
| `indent!` | 15,128.0 | 2,595.8 | 2.51×, 6.26×, 6.32×, 5.40× |
| `truncate_bytes_unicode` | 4,407.3 | 1,400.5 | 2.57×, 3.94×, 2.91×, 4.34× |
| `tidy_bytes` | 303.4 | 254.3 | 0.41×, 1.59×, 0.92×, 0.67× |
| `tidy_bytes_unicode` | 119.1 | 160.2 | 2.11×, 0.82×, 0.64×, 0.85× |
| `tidy_bytes_repair` | 3,650.0 | 823.4 | 5.36×, 7.70×, 3.51×, 3.13× |
| `tidy_bytes_force` | 1,790.0 | 881.4 | 3.88×, 2.18×, 1.90×, 1.74× |
| `stringify_keys` (control) | 1,642.5 | 1,641.1 | 0.95×, 1.03×, 0.93×, 1.05× |
| `symbolize_keys` (control) | 1,995.3 | 2,229.2 | 0.93×, 0.72×, 0.99×, 0.99× |
| `deep_dup` (control) | 2,562.3 | 2,573.9 | 0.94×, 0.91×, 1.11×, 0.99× |
| `to_query` (control) | 24,407.0 | 14,053.7 | 0.97×, 0.92×, 1.93×, 2.27× |
| `to_query_flat` (control) | 14,582.8 | 14,533.5 | 1.05×, 0.80×, 1.11×, 0.96× |
| `to_query_namespace` (control) | 11,999.5 | 11,131.8 | 1.09×, 0.94×, 1.19×, 0.98× |
| `deep_stringify_keys` (control) | 3,964.3 | 3,738.6 | 0.96×, 0.95×, 0.99×, 1.17× |
| `deep_symbolize_keys` (control) | 3,831.4 | 4,034.8 | 0.65×, 1.94×, 1.06×, 0.99× |
| `issue_card` | 12,971.6 | 5,322.4 | 3.00×, 1.34×, 2.63×, 2.42× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-2` with at least 100,000 warmup calls per workload.

| Operation | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,485.6 | 4,863.6 | 3.32×, 1.42×, 1.61×, 2.31× |
| `singularize` | 19,586.0 | 4,656.3 | 4.34×, 1.80×, 5.06×, 4.99× |
| `tableize` | 28,242.7 | 7,134.8 | 4.20×, 2.24×, 3.16×, 4.88× |
| `classify` | 17,874.6 | 8,670.6 | 2.53×, 1.31×, 1.95×, 2.07× |
| `dasherize` (control) | 1,698.4 | 859.2 | 2.40×, 0.49×, 1.68×, 2.91× |
| `underscore` | 10,273.5 | 3,190.0 | 2.29×, 1.20×, 3.69×, 7.39× |
| `camelize` (control) | 6,513.3 | 4,114.6 | 2.46×, 0.71×, 0.72×, 4.46× |
| `humanize` | 3,326.0 | 3,398.7 | 1.39×, 0.73×, 3.08×, 0.70× |
| `titleize` | 26,677.5 | 2,882.8 | 8.40×, 27.40×, 8.98×, 8.10× |
| `parameterize` (control) | 1,862.3 | 1,748.9 | 1.03×, 0.82×, 1.07×, 2.27× |
| `interpolate` | 9,140.9 | 9,617.9 | 1.52×, 1.18×, 0.72×, 1.49× |
| `interpolate_notice` | 5,548.1 | 7,193.0 | 3.21×, 0.38×, 0.87×, 0.51× |
| `interpolate_long` | 21,897.1 | 11,999.8 | 1.87×, 1.00×, 1.66×, 4.06× |
| `transliterate_ascii` | 155.0 | 145.8 | 0.07×, 1.01×, 16.88×, 0.96× |
| `transliterate` | 7,141.6 | 8,623.3 | 1.43×, 1.78×, 0.95×, 0.35× |
| `transliterate_decomposed` | 6,916.6 | 8,548.6 | 0.97×, 0.43×, 0.84×, 0.72× |
| `transliterate_long` | 20,949.6 | 16,383.1 | 1.33×, 0.94×, 1.32×, 1.69× |
| `parameterize_unicode` | 8,480.1 | 10,722.0 | 1.54×, 0.31×, 0.83×, 0.66× |
| `parameterize_long` | 47,329.8 | 31,239.1 | 1.14×, 2.15×, 1.03×, 2.06× |
| `truncate` (control) | 705.4 | 646.3 | 5.88×, 1.37×, 1.08×, 0.13× |
| `truncate_separator` (control) | 997.1 | 2,490.0 | 1.23×, 0.09×, 1.20×, 0.07× |
| `truncate_unicode` (control) | 288.1 | 834.0 | 0.19×, 0.91×, 6.74×, 0.16× |
| `remove` (control) | 1,173.0 | 1,394.7 | 1.10×, 0.51×, 0.78×, 0.52× |
| `remove!` (control) | 1,226.3 | 1,303.2 | 1.82×, 0.58×, 1.04×, 1.06× |
| `html_escape_once` (control) | 5,490.8 | 11,193.8 | 0.91×, 0.46×, 0.89×, 0.52× |
| `truncate_words` | 2,838.9 | 731.2 | 7.01×, 5.94×, 5.32×, 2.63× |
| `truncate_words_omission` | 5,022.4 | 1,017.3 | 6.47×, 5.53×, 2.18×, 4.74× |
| `truncate_words_separator` | 2,770.8 | 482.7 | 9.17×, 3.60×, 2.27×, 3.11× |
| `truncate_words_long` | 33,268.7 | 3,872.3 | 8.76×, 5.24×, 8.43×, 10.83× |
| `truncate_bytes_no_omission` | 41,612.1 | 3,740.7 | 17.69×, 8.90×, 15.51×, 4.05× |
| `truncate_bytes_marker` | 6,444.0 | 3,205.2 | 2.50×, 0.97×, 1.59×, 2.89× |
| `truncate_bytes` | 40,978.7 | 2,659.7 | 17.41×, 21.51×, 14.68×, 7.76× |
| `squish` | 11,389.0 | 4,922.0 | 2.66×, 2.32×, 1.47×, 2.46× |
| `squish!` | 10,559.8 | 4,475.7 | 2.59×, 2.49×, 2.35×, 1.92× |
| `strip_heredoc` | 7,866.3 | 3,787.6 | 1.92×, 1.98×, 2.27×, 2.14× |
| `blank?` (control) | 454.3 | 241.4 | 1.48×, 2.29×, 1.10×, 1.82× |
| `xml_name_escape` | 893.5 | 254.5 | 1.29×, 0.81×, 1.38×, 6.00× |
| `xml_name_escape_unicode` | 2,701.2 | 3,562.9 | 0.72×, 0.39×, 0.87×, 0.82× |
| `json_escape` (control) | 5,908.8 | 4,767.8 | 1.56×, 1.53×, 0.90×, 0.48× |
| `unwrapped_html_escape` (control) | 408.6 | 623.8 | 1.04×, 0.95×, 0.53×, 0.50× |
| `html_escape` (control) | 370.6 | 747.1 | 6.25×, 0.43×, 0.17×, 0.52× |
| `present?` (control) | 165.7 | 140.5 | 0.99×, 0.62×, 1.28×, 1.47× |
| `presence` (control) | 315.5 | 535.6 | 1.88×, 1.00×, 0.24×, 0.90× |
| `indent` | 32,318.2 | 4,198.6 | 6.58×, 7.77×, 9.32×, 7.48× |
| `indent!` | 31,561.6 | 4,479.6 | 8.25×, 4.42×, 6.27×, 7.47× |
| `truncate_bytes_unicode` | 6,393.0 | 3,224.3 | 2.20×, 1.52×, 1.60×, 2.14× |
| `tidy_bytes` | 507.4 | 532.3 | 0.96×, 0.41×, 0.94×, 6.55× |
| `tidy_bytes_unicode` | 231.0 | 353.9 | 0.28×, 0.35×, 1.10×, 0.65× |
| `tidy_bytes_repair` | 5,648.8 | 3,393.2 | 2.59×, 1.28×, 2.17×, 1.84× |
| `tidy_bytes_force` | 4,448.4 | 2,794.6 | 2.27×, 0.39×, 1.47×, 1.64× |
| `stringify_keys` (control) | 1,808.6 | 1,985.5 | 2.63×, 1.03×, 0.30×, 0.80× |
| `symbolize_keys` (control) | 4,936.4 | 4,658.2 | 1.06×, 2.13×, 0.97×, 0.98× |
| `deep_dup` (control) | 2,751.2 | 2,593.4 | 1.02×, 1.10×, 0.46×, 1.11× |
| `to_query` | 170,068.2 | 78,485.1 | 2.64×, 2.15×, 1.70×, 2.05× |
| `to_query_flat` | 145,756.1 | 84,319.7 | 2.39×, 1.74×, 1.70×, 1.67× |
| `to_query_namespace` | 248,264.5 | 67,897.1 | 3.79×, 3.76×, 3.53×, 2.90× |
| `deep_stringify_keys` (control) | 8,923.4 | 4,825.1 | 1.28×, 3.05×, 1.21×, 1.04× |
| `deep_symbolize_keys` (control) | 8,962.1 | 13,811.8 | 0.97×, 0.64×, 0.56×, 1.06× |
| `issue_card` | 48,465.1 | 17,801.5 | 5.78×, 1.29×, 3.51×, 2.31× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

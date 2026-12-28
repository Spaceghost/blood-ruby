# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

## Formatting one issue card

We used 14 Redmine issue titles. Each time covers five string calls together. They make a URL slug, a three-word preview, a field label and a model title. These timings exclude HTML rendering and database queries.

```ruby
[title.parameterize, title.truncate_words(3), field.humanize, model.camelize.titleize]
```

| Engine | Rails (µs) | Rails + gem (µs) | Speedup | Pairs faster |
| --- | ---: | ---: | ---: | ---: |
| CRuby | 31.22 | 2.57 | 12.12× | 4 of 4 |
| JRuby | 18.82 | 8.74 | 2.15× | 4 of 4 |
| TruffleRuby | 85.89 | 25.24 | 3.40× | 4 of 4 |

## Speedup by operation

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 12.12× | 2.15× | 3.40× |
| `pluralize` | 6.44× | 3.04× | 3.29× |
| `singularize` | 8.64× | 3.14× | 3.05× |
| `tableize` | 5.96× | 1.92× | 4.44× |
| `classify` | 4.28× | 2.53× | 2.11× |
| `dasherize` | 1.14× | — | — |
| `underscore` | 4.92× | 1.75× | 3.35× |
| `camelize` | 4.62× | 2.06× | — |
| `humanize` | 3.42× | 1.40× | 1.21× |
| `titleize` | 11.13× | 5.69× | 10.54× |
| `parameterize` | 4.93× | 1.93× | — |
| `interpolate` | 2.03× | 1.06× | 0.68× |
| `interpolate_notice` | 1.87× | 0.93× | 1.30× |
| `interpolate_long` | 2.90× | 1.52× | 2.34× |
| `transliterate_ascii` | 1.39× | 0.77× | 1.63× |
| `transliterate` | 2.43× | 1.00× | 0.29× |
| `transliterate_decomposed` | 3.49× | 1.00× | 1.45× |
| `transliterate_long` | 6.39× | 1.71× | 1.42× |
| `parameterize_unicode` | 2.89× | 0.93× | 0.95× |
| `parameterize_long` | 7.13× | 1.95× | 1.19× |
| `truncate` | 1.77× | — | — |
| `truncate_separator` | 1.42× | — | — |
| `truncate_unicode` | 1.63× | — | — |
| `remove` | 5.48× | — | — |
| `remove!` | 3.84× | — | — |
| `html_escape_once` | 3.04× | — | — |
| `truncate_words` | 43.44× | 2.55× | 5.60× |
| `truncate_words_omission` | 21.91× | 3.03× | 2.67× |
| `truncate_words_separator` | 14.49× | 4.10× | 3.10× |
| `truncate_words_long` | 15.82× | 6.98× | 4.97× |
| `truncate_bytes_no_omission` | 110.12× | 34.44× | 11.84× |
| `truncate_bytes_marker` | 5.44× | 3.32× | 2.94× |
| `truncate_bytes` | 125.20× | 33.31× | 12.50× |
| `squish` | 10.17× | 3.65× | 3.76× |
| `squish!` | 7.99× | 3.58× | 2.42× |
| `strip_heredoc` | 15.45× | 7.17× | 2.53× |
| `blank?` | 2.11× | 1.26× | — |
| `xml_name_escape` | 3.91× | 1.99× | 0.65× |
| `xml_name_escape_unicode` | 6.56× | 1.73× | 0.67× |
| `json_escape` | 2.68× | — | — |
| `unwrapped_html_escape` | 1.49× | — | — |
| `html_escape` | 1.07× | — | — |
| `present?` | 2.51× | 2.88× | — |
| `presence` | 1.84× | 1.46× | — |
| `indent` | 10.25× | 5.25× | 8.01× |
| `indent!` | 9.47× | 6.15× | 4.76× |
| `truncate_bytes_unicode` | 7.04× | 3.73× | 1.55× |
| `tidy_bytes` | 1.13× | 1.51× | 0.67× |
| `tidy_bytes_unicode` | 1.35× | 1.19× | 1.06× |
| `tidy_bytes_repair` | 13.43× | 4.49× | 1.48× |
| `tidy_bytes_force` | 5.88× | 2.66× | 1.79× |
| `stringify_keys` | 1.80× | — | — |
| `symbolize_keys` | 1.25× | — | — |
| `deep_dup` | 1.15× | — | — |
| `to_query` | 1.52× | — | 2.18× |
| `to_query_flat` | 1.40× | — | 1.43× |
| `to_query_namespace` | 1.36× | — | 3.30× |
| `deep_stringify_keys` | 4.58× | — | — |
| `deep_symbolize_keys` | 4.20× | — | — |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They can benefit indirectly when the adapter accelerates methods they call.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. We add multilingual place names and labels to 14 ASCII issue subjects. Decomposed cases use NFD, and long cases join six consecutive decomposed subjects. Input preparation is outside the timer. The I18n cases use Redmine's English issue updates and failed-save notices. The long case repeats a joined pair with a percent escape four times and exercises repeated placeholders. For nested keys, we build synthetic issue payloads from those inputs and verify the key types and insertion order at every depth. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The tidy_bytes variants use original subjects, an added UTF-8 prefix, or synthetic Windows-1252 quotation marks with and without forced conversion. The repair ratios describe damaged input only. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Operation | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,368.0 | 1,454.3 | 6.37×, 6.85×, 6.45×, 6.42× |
| `singularize` | 12,366.6 | 1,430.6 | 8.87×, 9.34×, 5.97×, 8.64× |
| `tableize` | 11,984.7 | 2,010.3 | 8.11×, 5.80×, 4.58×, 6.27× |
| `classify` | 14,804.3 | 3,459.7 | 3.37×, 3.04×, 5.06×, 6.79× |
| `dasherize` | 232.0 | 203.3 | 1.20×, 0.61×, 1.22×, 1.04× |
| `underscore` | 2,018.8 | 410.7 | 6.30×, 5.87×, 4.63×, 4.06× |
| `camelize` | 2,159.7 | 467.9 | 5.71×, 5.24×, 3.43×, 4.21× |
| `humanize` | 2,679.5 | 782.9 | 3.01×, 2.62×, 6.96×, 3.89× |
| `titleize` | 7,132.9 | 640.7 | 16.09×, 10.14×, 7.86×, 14.16× |
| `parameterize` | 2,778.5 | 564.0 | 2.98×, 4.89×, 4.59×, 6.46× |
| `interpolate` | 4,911.8 | 2,420.6 | 1.98×, 1.96×, 2.21×, 2.05× |
| `interpolate_notice` | 6,078.0 | 3,256.7 | 2.13×, 1.80×, 1.61×, 1.98× |
| `interpolate_long` | 47,755.8 | 16,466.0 | 3.19×, 3.07×, 2.43×, 2.82× |
| `transliterate_ascii` | 215.7 | 155.4 | 1.36×, 1.56×, 1.27×, 1.16× |
| `transliterate` | 12,680.0 | 5,228.7 | 2.95×, 1.43×, 2.26×, 2.80× |
| `transliterate_decomposed` | 15,993.6 | 4,579.9 | 4.17×, 3.06×, 4.67×, 2.71× |
| `transliterate_long` | 61,900.5 | 9,693.3 | 7.80×, 6.84×, 4.99×, 6.18× |
| `parameterize_unicode` | 15,441.0 | 5,335.1 | 3.06×, 3.68×, 2.69×, 2.91× |
| `parameterize_long` | 81,115.1 | 11,371.2 | 6.59×, 7.84×, 6.40×, 7.29× |
| `truncate` | 291.7 | 165.1 | 1.92×, 2.63×, 1.60×, 1.41× |
| `truncate_separator` | 486.9 | 343.4 | 1.33×, 0.83×, 1.30×, 1.63× |
| `truncate_unicode` | 1,007.6 | 618.9 | 2.34×, 1.51×, 1.00×, 1.74× |
| `remove` | 1,242.4 | 226.7 | 6.02×, 6.14×, 4.75×, 4.54× |
| `remove!` | 1,127.8 | 293.5 | 6.79×, 4.15×, 2.16×, 3.52× |
| `html_escape_once` | 5,049.9 | 1,662.6 | 3.06×, 1.55×, 3.44×, 2.58× |
| `truncate_words` | 9,867.1 | 227.2 | 40.81×, 37.79×, 38.00×, 47.48× |
| `truncate_words_omission` | 9,921.8 | 452.9 | 27.10×, 26.82×, 16.67×, 21.04× |
| `truncate_words_separator` | 5,284.8 | 364.7 | 18.17×, 14.02×, 11.48×, 15.03× |
| `truncate_words_long` | 19,162.4 | 1,211.6 | 18.42×, 8.06×, 16.32×, 16.27× |
| `truncate_bytes_no_omission` | 37,951.1 | 344.6 | 105.38×, 127.92×, 99.91×, 121.65× |
| `truncate_bytes_marker` | 3,207.9 | 589.8 | 6.19×, 4.82×, 6.15×, 10.03× |
| `truncate_bytes` | 38,603.6 | 308.3 | 86.51×, 109.80×, 188.78×, 175.80× |
| `squish` | 15,075.2 | 1,482.8 | 4.51×, 11.84×, 12.27×, 8.53× |
| `squish!` | 14,297.0 | 1,788.3 | 9.39×, 7.48×, 7.51×, 11.36× |
| `strip_heredoc` | 20,202.3 | 1,307.6 | 16.26×, 14.72×, 19.99×, 12.17× |
| `blank?` | 207.2 | 98.1 | 2.27×, 2.10×, 2.10×, 1.99× |
| `xml_name_escape` | 493.4 | 126.1 | 3.02×, 4.18×, 3.09×, 5.04× |
| `xml_name_escape_unicode` | 4,589.4 | 699.9 | 6.62×, 7.72×, 6.50×, 4.90× |
| `json_escape` | 5,340.7 | 1,991.2 | 2.54×, 2.91×, 6.69×, 2.51× |
| `unwrapped_html_escape` | 204.7 | 137.7 | 1.51×, 1.59×, 1.35×, 1.54× |
| `html_escape` | 482.9 | 452.2 | 1.10×, 1.00×, 1.86×, 1.02× |
| `present?` | 315.9 | 125.8 | 3.95×, 1.93×, 3.06×, 2.02× |
| `presence` | 268.3 | 146.2 | 0.93×, 1.87×, 1.83×, 1.84× |
| `indent` | 17,129.0 | 1,671.3 | 9.58×, 9.43×, 11.35×, 10.64× |
| `indent!` | 17,324.5 | 1,829.1 | 5.34×, 10.51×, 9.48×, 8.96× |
| `truncate_bytes_unicode` | 3,395.0 | 482.3 | 8.27×, 3.74×, 5.97×, 7.59× |
| `tidy_bytes` | 86.3 | 76.6 | 1.20×, 1.02×, 1.15×, 1.12× |
| `tidy_bytes_unicode` | 150.2 | 111.3 | 1.31×, 1.55×, 1.34×, 0.84× |
| `tidy_bytes_repair` | 3,600.2 | 268.0 | 16.03×, 12.72×, 11.05×, 13.46× |
| `tidy_bytes_force` | 1,576.1 | 268.3 | 5.43×, 6.56×, 7.88×, 5.06× |
| `stringify_keys` | 4,520.4 | 2,514.8 | 1.17×, 1.48×, 1.94×, 1.82× |
| `symbolize_keys` | 4,949.2 | 3,964.7 | 1.01×, 1.55×, 1.17×, 1.33× |
| `deep_dup` | 5,127.4 | 4,439.6 | 1.38×, 1.26×, 0.91×, 1.29× |
| `to_query` | 19,598.4 | 12,886.3 | 1.42×, 1.72×, 1.58×, 1.38× |
| `to_query_flat` | 19,988.4 | 14,304.1 | 1.26×, 1.44×, 1.35×, 1.52× |
| `to_query_namespace` | 17,481.2 | 12,846.5 | 1.60×, 1.41×, 1.20×, 1.32× |
| `deep_stringify_keys` | 7,385.9 | 1,611.3 | 4.51×, 4.51×, 4.82×, 4.80× |
| `deep_symbolize_keys` | 8,038.2 | 1,912.8 | 4.93×, 3.96×, 3.01×, 3.97× |
| `issue_card` | 31,216.4 | 2,574.7 | 12.64×, 15.57×, 12.59×, 11.62× |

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

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Operation | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 12,944.3 | 4,264.0 | 3.37×, 2.97×, 2.80×, 2.69× |
| `singularize` | 15,210.7 | 4,837.6 | 3.05×, 3.29×, 2.71×, 4.17× |
| `tableize` | 12,882.3 | 6,693.1 | 1.84×, 2.12×, 2.50×, 1.86× |
| `classify` | 17,213.0 | 6,796.8 | 3.86×, 2.38×, 2.04×, 2.20× |
| `dasherize` (control) | 472.6 | 818.0 | 0.32×, 0.45×, 1.09×, 0.93× |
| `underscore` | 1,530.1 | 872.4 | 1.47×, 1.38×, 1.52×, 4.31× |
| `camelize` | 1,936.0 | 941.8 | 1.90×, 2.66×, 2.01×, 1.71× |
| `humanize` | 1,866.5 | 1,337.8 | 0.79×, 1.88×, 1.13×, 1.79× |
| `titleize` | 6,058.1 | 1,065.6 | 4.73×, 5.49×, 6.04×, 6.06× |
| `parameterize` | 2,528.6 | 1,309.5 | 1.46×, 1.76×, 1.78×, 2.08× |
| `interpolate` | 4,183.4 | 3,956.3 | 1.26×, 0.93×, 1.60×, 0.94× |
| `interpolate_notice` | 5,359.3 | 5,785.9 | 0.65×, 0.73×, 1.11×, 1.15× |
| `interpolate_long` | 46,353.1 | 30,484.8 | 1.48×, 1.83×, 1.05×, 1.76× |
| `transliterate_ascii` | 127.4 | 164.7 | 1.37×, 1.73×, 0.35×, 0.63× |
| `transliterate` | 11,977.7 | 12,021.8 | 1.08×, 0.92×, 1.22×, 0.82× |
| `transliterate_decomposed` | 11,486.9 | 11,480.4 | 0.98×, 1.18×, 0.84×, 0.97× |
| `transliterate_long` | 59,429.7 | 34,690.9 | 1.42×, 3.11×, 1.64×, 1.61× |
| `parameterize_unicode` | 15,105.2 | 16,190.6 | 0.84×, 1.02×, 0.88×, 0.86× |
| `parameterize_long` | 74,695.1 | 38,207.3 | 1.87×, 1.71×, 2.21×, 2.88× |
| `truncate` (control) | 849.2 | 802.9 | 1.13×, 0.78×, 0.65×, 1.27× |
| `truncate_separator` (control) | 364.4 | 403.9 | 0.84×, 1.30×, 4.50×, 0.57× |
| `truncate_unicode` (control) | 1,048.4 | 860.9 | 1.21×, 1.39×, 1.28×, 0.93× |
| `remove` (control) | 1,638.2 | 848.2 | 2.08×, 2.30×, 1.38×, 1.89× |
| `remove!` (control) | 915.8 | 708.3 | 1.26×, 4.72×, 1.31×, 0.30× |
| `html_escape_once` (control) | 2,859.3 | 2,526.2 | 0.76×, 1.16×, 1.91×, 1.28× |
| `truncate_words` | 3,016.2 | 1,182.9 | 1.83×, 1.97×, 4.11×, 3.16× |
| `truncate_words_omission` | 3,573.9 | 1,179.7 | 3.62×, 2.85×, 3.52×, 2.50× |
| `truncate_words_separator` | 2,087.4 | 509.6 | 2.93×, 3.27×, 5.16×, 7.25× |
| `truncate_words_long` | 14,766.9 | 2,115.1 | 6.26×, 7.90×, 8.50×, 5.52× |
| `truncate_bytes_no_omission` | 41,577.6 | 1,207.1 | 29.02×, 28.12×, 37.97×, 36.82× |
| `truncate_bytes_marker` | 5,324.3 | 1,602.6 | 4.05×, 2.91×, 4.27×, 1.85× |
| `truncate_bytes` | 41,393.5 | 1,242.7 | 25.57×, 26.13×, 48.11×, 50.62× |
| `squish` | 12,617.9 | 3,459.7 | 4.32×, 3.43×, 5.46×, 2.55× |
| `squish!` | 11,668.1 | 3,262.8 | 4.05×, 2.23×, 5.19×, 2.71× |
| `strip_heredoc` | 24,560.3 | 3,425.2 | 8.75×, 6.84×, 5.83×, 6.68× |
| `blank?` | 295.2 | 233.3 | 6.15×, 0.64×, 1.63×, 0.89× |
| `xml_name_escape` | 880.5 | 442.1 | 2.89×, 1.39×, 1.39×, 1.75× |
| `xml_name_escape_unicode` | 3,453.2 | 1,995.9 | 1.73×, 2.28×, 1.37×, 1.84× |
| `json_escape` (control) | 4,244.4 | 4,635.3 | 1.09×, 0.68×, 0.88×, 1.06× |
| `unwrapped_html_escape` (control) | 475.0 | 415.0 | 0.63×, 1.94×, 0.95×, 0.82× |
| `html_escape` (control) | 1,020.0 | 424.3 | 2.85×, 5.35×, 1.08×, 1.25× |
| `present?` | 461.9 | 160.6 | 14.77×, 2.16×, 2.27×, 1.44× |
| `presence` | 516.9 | 353.6 | 1.08×, 0.71×, 1.01×, 8.05× |
| `indent` | 21,196.1 | 4,041.2 | 6.89×, 3.64×, 5.36×, 4.85× |
| `indent!` | 20,248.0 | 3,290.6 | 6.10×, 6.18×, 6.55×, 3.48× |
| `truncate_bytes_unicode` | 5,116.0 | 1,371.6 | 4.80×, 5.35×, 1.79×, 3.10× |
| `tidy_bytes` | 724.2 | 478.3 | 3.26×, 0.37×, 2.19×, 2.17× |
| `tidy_bytes_unicode` | 177.5 | 148.7 | 1.37×, 1.05×, 0.65×, 1.85× |
| `tidy_bytes_repair` | 4,056.4 | 902.5 | 3.97×, 8.37×, 3.57×, 5.20× |
| `tidy_bytes_force` | 2,556.9 | 962.7 | 3.63×, 2.41×, 1.79×, 3.15× |
| `stringify_keys` (control) | 1,976.1 | 1,960.6 | 0.74×, 1.08×, 1.08×, 1.07× |
| `symbolize_keys` (control) | 2,159.4 | 2,582.1 | 1.17×, 0.76×, 0.93×, 0.68× |
| `deep_dup` (control) | 3,025.3 | 3,156.5 | 1.10×, 1.93×, 0.65×, 0.93× |
| `to_query` (control) | 19,926.3 | 28,205.5 | 0.86×, 1.01×, 0.64×, 0.97× |
| `to_query_flat` (control) | 16,754.0 | 17,186.9 | 0.96×, 0.81×, 0.98×, 1.15× |
| `to_query_namespace` (control) | 14,831.6 | 13,402.6 | 1.13×, 0.87×, 1.23×, 1.15× |
| `deep_stringify_keys` (control) | 5,187.9 | 4,725.4 | 2.10×, 0.89×, 1.36×, 0.24× |
| `deep_symbolize_keys` (control) | 4,510.3 | 4,923.9 | 1.01×, 0.96×, 0.85×, 0.71× |
| `issue_card` | 18,820.4 | 8,741.7 | 4.00×, 2.42×, 1.69×, 1.81× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Operation | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 22,378.6 | 6,794.3 | 5.22×, 2.50×, 3.75×, 4.07× |
| `singularize` | 22,228.7 | 7,286.4 | 3.29×, 1.40×, 4.98×, 4.65× |
| `tableize` | 41,707.7 | 9,391.9 | 5.51×, 3.79×, 6.63×, 3.72× |
| `classify` | 28,942.6 | 13,686.2 | 4.49×, 1.85×, 1.79×, 1.54× |
| `dasherize` (control) | 1,465.9 | 1,659.3 | 1.29×, 0.61×, 0.65×, 0.84× |
| `underscore` | 16,823.2 | 5,018.1 | 2.27×, 1.61×, 5.68×, 10.10× |
| `camelize` (control) | 10,334.1 | 4,192.1 | 2.22×, 0.43×, 3.79×, 2.92× |
| `humanize` | 6,261.4 | 5,178.8 | 1.45×, 0.94×, 3.95×, 0.61× |
| `titleize` | 48,109.7 | 4,564.7 | 12.61×, 11.45×, 6.12×, 13.19× |
| `parameterize` (control) | 2,988.2 | 1,810.4 | 2.51×, 1.32×, 2.07×, 0.82× |
| `interpolate` | 12,087.8 | 17,796.5 | 1.09×, 0.49×, 1.05×, 0.33× |
| `interpolate_notice` | 12,034.4 | 9,250.2 | 3.74×, 1.02×, 0.80×, 0.48× |
| `interpolate_long` | 41,712.4 | 17,812.5 | 2.87×, 2.34×, 2.00×, 2.42× |
| `transliterate_ascii` | 733.3 | 448.8 | 1.18×, 1.04×, 1.91×, 1.97× |
| `transliterate` | 5,425.3 | 18,991.2 | 0.57×, 0.45×, 0.56×, 0.21× |
| `transliterate_decomposed` | 16,468.5 | 11,329.8 | 1.52×, 1.03×, 1.62×, 0.71× |
| `transliterate_long` | 40,816.9 | 28,688.5 | 1.60×, 1.60×, 0.95×, 1.81× |
| `parameterize_unicode` | 16,609.4 | 17,536.5 | 1.09×, 2.06×, 0.45×, 0.38× |
| `parameterize_long` | 62,221.6 | 52,239.2 | 0.77×, 1.59×, 0.83×, 1.91× |
| `truncate` (control) | 1,024.8 | 1,707.2 | 13.11×, 0.13×, 0.63×, 0.59× |
| `truncate_separator` (control) | 2,059.5 | 1,505.2 | 0.69×, 0.16×, 0.48×, 6.44× |
| `truncate_unicode` (control) | 554.6 | 2,527.6 | 1.06×, 1.15×, 0.04×, 1.31× |
| `remove` (control) | 1,949.7 | 2,868.2 | 1.02×, 1.54×, 0.35×, 0.58× |
| `remove!` (control) | 1,755.1 | 2,026.5 | 0.99×, 0.94×, 1.64×, 0.79× |
| `html_escape_once` (control) | 14,813.7 | 14,432.8 | 1.02×, 1.67×, 1.02×, 0.93× |
| `truncate_words` | 5,418.2 | 967.6 | 9.42×, 2.79×, 6.64×, 4.39× |
| `truncate_words_omission` | 5,201.9 | 1,945.9 | 1.89×, 3.38×, 1.15×, 5.36× |
| `truncate_words_separator` | 3,481.0 | 1,123.2 | 2.18×, 3.98×, 2.35×, 1.09× |
| `truncate_words_long` | 41,988.5 | 8,448.7 | 6.82×, 4.62×, 4.19×, 6.55× |
| `truncate_bytes_no_omission` | 54,127.0 | 4,572.4 | 13.91×, 9.56×, 4.52×, 14.20× |
| `truncate_bytes_marker` | 12,189.2 | 4,145.3 | 2.93×, 2.08×, 0.77×, 3.13× |
| `truncate_bytes` | 47,762.0 | 3,820.4 | 19.36×, 9.89×, 12.99×, 11.47× |
| `squish` | 20,696.5 | 5,508.8 | 8.06×, 2.16×, 1.98×, 3.19× |
| `squish!` | 16,834.9 | 6,942.7 | 2.83×, 1.65×, 3.73×, 2.40× |
| `strip_heredoc` | 17,372.1 | 6,876.9 | 1.10×, 3.33×, 1.85×, 3.77× |
| `blank?` (control) | 228.7 | 1,794.4 | 0.57×, 0.33×, 0.07×, 0.79× |
| `xml_name_escape` | 1,151.6 | 1,761.1 | 0.84×, 0.82×, 0.71×, 0.64× |
| `xml_name_escape_unicode` | 3,355.9 | 5,011.4 | 0.55×, 0.50×, 1.01×, 0.70× |
| `json_escape` (control) | 15,146.9 | 11,040.5 | 3.02×, 1.06×, 0.39×, 1.65× |
| `unwrapped_html_escape` (control) | 1,707.9 | 1,642.9 | 0.67×, 1.71×, 2.05×, 0.35× |
| `html_escape` (control) | 1,817.7 | 637.2 | 22.92×, 1.23×, 1.42×, 0.86× |
| `present?` (control) | 244.6 | 141.3 | 1.07×, 1.13×, 2.11×, 12.40× |
| `presence` (control) | 1,033.8 | 833.3 | 1.59×, 1.15×, 0.23×, 0.80× |
| `indent` | 51,477.6 | 6,427.3 | 7.35×, 8.01×, 9.90×, 8.01× |
| `indent!` | 40,665.5 | 8,551.5 | 7.52×, 9.93×, 3.61×, 3.79× |
| `truncate_bytes_unicode` | 6,955.1 | 4,494.0 | 2.05×, 2.85×, 2.06×, 1.19× |
| `tidy_bytes` | 680.3 | 1,016.3 | 0.47×, 0.82×, 0.56×, 2.29× |
| `tidy_bytes_unicode` | 430.1 | 404.5 | 0.27×, 1.24×, 22.40×, 0.42× |
| `tidy_bytes_repair` | 11,758.9 | 7,956.0 | 1.71×, 1.77×, 1.29×, 1.65× |
| `tidy_bytes_force` | 8,348.2 | 4,657.3 | 0.82×, 4.31×, 2.21×, 1.21× |
| `stringify_keys` (control) | 2,535.3 | 1,595.2 | 0.82×, 2.09×, 0.97×, 1.69× |
| `symbolize_keys` (control) | 7,380.8 | 9,215.6 | 1.01×, 0.98×, 0.48×, 0.99× |
| `deep_dup` (control) | 6,454.5 | 6,221.4 | 1.65×, 0.63×, 0.46×, 1.99× |
| `to_query` | 245,056.5 | 112,601.8 | 1.19×, 3.90×, 2.81×, 1.44× |
| `to_query_flat` | 229,600.3 | 160,321.4 | 1.92×, 1.15×, 1.26×, 1.64× |
| `to_query_namespace` | 443,406.9 | 134,359.9 | 4.54×, 3.27×, 4.13×, 2.62× |
| `deep_stringify_keys` (control) | 13,118.6 | 10,835.3 | 2.67×, 1.04×, 0.90×, 1.58× |
| `deep_symbolize_keys` (control) | 13,589.4 | 15,764.3 | 1.16×, 0.53×, 0.96×, 0.74× |
| `issue_card` | 85,889.6 | 25,237.6 | 4.26×, 2.49×, 5.62×, 2.00× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

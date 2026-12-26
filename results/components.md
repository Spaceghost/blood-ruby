# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 13.03× | 2.69× | 2.64× |
| `pluralize` | 6.56× | 2.30× | 2.44× |
| `singularize` | 7.77× | 2.86× | 3.09× |
| `tableize` | 6.14× | 2.65× | 3.93× |
| `classify` | 5.75× | 2.70× | 2.35× |
| `dasherize` | 1.10× | — | — |
| `underscore` | 4.37× | 1.20× | 2.28× |
| `camelize` | 4.47× | 1.95× | 0.74× |
| `humanize` | 5.57× | 1.94× | 0.94× |
| `titleize` | 13.18× | 4.80× | 7.03× |
| `parameterize` | 6.49× | 1.51× | — |
| `truncate` | 1.42× | — | — |
| `remove` | 4.67× | — | — |
| `remove!` | 3.23× | — | — |
| `html_escape_once` | 2.64× | — | — |
| `truncate_words` | 37.46× | 3.59× | 1.16× |
| `truncate_bytes` | 159.03× | 24.72× | 13.81× |
| `squish` | 10.16× | 4.77× | 2.62× |
| `squish!` | 8.79× | 4.11× | 2.59× |
| `strip_heredoc` | 15.51× | 7.41× | 1.47× |
| `blank?` | 2.27× | — | — |
| `xml_name_escape` | 3.91× | — | — |
| `json_escape` | 2.17× | — | — |
| `unwrapped_html_escape` | 1.56× | — | — |
| `html_escape` | 1.16× | — | — |
| `present?` | 1.93× | — | — |
| `presence` | 1.80× | — | — |
| `indent` | 8.92× | 5.45× | 6.09× |
| `indent!` | 8.01× | 4.59× | 8.43× |
| `truncate_bytes_unicode` | 6.83× | 3.34× | 2.19× |

Rails still implements `tableize`, `classify`, `present?`, `presence` and `html_escape`. They benefit indirectly when the adapter accelerates methods they call. The `issue_card` row combines five calls to make a slug, a three-word summary, a field label and a model title. That synthetic workload excludes HTML rendering and database queries.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. Each bang method starts with a fresh copy on both sides. The Unicode truncation case adds `更新 👩🏽‍💻 · ` to each subject and asks for 18 bytes, cutting through the emoji.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,619.5 | 1,313.4 | 6.56×, 5.48×, 6.55×, 6.65× |
| `singularize` | 10,038.1 | 1,292.1 | 7.82×, 7.46×, 8.02×, 7.72× |
| `tableize` | 10,480.0 | 1,706.1 | 6.68×, 6.11×, 6.09×, 6.07× |
| `classify` | 11,836.3 | 2,058.7 | 5.97×, 5.69×, 5.75×, 5.73× |
| `dasherize` | 214.1 | 194.8 | 1.10×, 1.09×, 1.11×, 0.98× |
| `underscore` | 1,544.1 | 353.5 | 3.09×, 4.55×, 4.40×, 4.25× |
| `camelize` | 1,891.9 | 423.0 | 4.68×, 4.52×, 4.33×, 4.47× |
| `humanize` | 2,344.7 | 421.2 | 5.51×, 5.69×, 5.53×, 5.60× |
| `titleize` | 5,975.2 | 453.5 | 13.27×, 12.89×, 13.05×, 13.48× |
| `parameterize` | 2,415.2 | 372.0 | 6.52×, 6.43×, 6.47×, 6.01× |
| `truncate` | 250.7 | 176.5 | 1.48×, 1.45×, 1.39×, 1.27× |
| `remove` | 1,043.2 | 223.6 | 4.90×, 4.69×, 4.47×, 4.64× |
| `remove!` | 938.8 | 290.7 | 3.13×, 3.36×, 3.26×, 3.20× |
| `html_escape_once` | 3,883.8 | 1,468.4 | 2.56×, 2.64×, 2.68×, 2.70× |
| `truncate_words` | 7,964.0 | 212.6 | 38.54×, 37.60×, 35.55×, 38.45× |
| `truncate_bytes` | 32,034.6 | 201.4 | 155.15×, 116.29×, 173.38×, 163.17× |
| `squish` | 12,056.0 | 1,186.4 | 10.43×, 10.24×, 9.95×, 10.11× |
| `squish!` | 12,103.3 | 1,376.3 | 8.77×, 8.95×, 8.85×, 8.57× |
| `strip_heredoc` | 18,218.8 | 1,174.9 | 15.41×, 15.77×, 15.51×, 15.47× |
| `blank?` | 201.6 | 88.9 | 2.27×, 2.32×, 2.29×, 2.09× |
| `xml_name_escape` | 417.6 | 106.7 | 3.66×, 4.08×, 4.01×, 3.79× |
| `json_escape` | 4,825.9 | 2,223.3 | 2.14×, 2.18×, 2.26×, 2.08× |
| `unwrapped_html_escape` | 191.6 | 122.7 | 1.57×, 1.57×, 1.56×, 1.49× |
| `html_escape` | 444.0 | 384.4 | 1.19×, 1.26×, 1.11×, 1.11× |
| `present?` | 228.1 | 118.4 | 1.95×, 1.67×, 1.94×, 1.90× |
| `presence` | 248.1 | 137.5 | 1.80×, 1.53×, 1.86×, 1.78× |
| `indent` | 13,193.3 | 1,478.3 | 8.88×, 9.17×, 8.97×, 8.93× |
| `indent!` | 13,105.1 | 1,637.1 | 8.14×, 8.18×, 7.80×, 7.93× |
| `truncate_bytes_unicode` | 2,885.8 | 422.6 | 6.97×, 6.87×, 6.81×, 6.60× |
| `issue_card` | 25,687.1 | 1,971.7 | 13.22×, 13.45×, 12.43×, 12.96× |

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
| `issue_card` | 67.14 | 6.00 |

## JRuby

`jruby 10.1.3.1 (4.0.9) 2026-12-03 6335ea54ea OpenJDK 64-Bit Server VM 21.0.13.1+2-LTS on 21.0.13.1+2-LTS +indy +jit [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,771.8 | 4,254.1 | 2.23×, 2.30×, 2.56×, 2.28× |
| `singularize` | 11,976.7 | 4,194.4 | 3.13×, 3.23×, 2.44×, 2.64× |
| `tableize` | 11,321.3 | 4,279.3 | 2.64×, 2.74×, 2.27×, 2.76× |
| `classify` | 13,439.0 | 4,971.0 | 2.63×, 2.21×, 2.75×, 2.94× |
| `dasherize` (control) | 203.2 | 196.0 | 1.10×, 0.97×, 0.37×, 0.97× |
| `underscore` | 1,164.3 | 973.0 | 1.00×, 1.72×, 0.86×, 1.50× |
| `camelize` | 1,541.7 | 792.3 | 2.06×, 2.25×, 1.89×, 1.10× |
| `humanize` | 1,818.2 | 938.2 | 1.98×, 1.89×, 1.24×, 1.86× |
| `titleize` | 4,533.2 | 945.0 | 3.21×, 4.55×, 5.01×, 5.16× |
| `parameterize` | 2,122.8 | 1,405.0 | 1.99×, 1.26×, 1.23×, 1.87× |
| `truncate` (control) | 141.4 | 800.0 | 0.16×, 0.18×, 0.28×, 0.40× |
| `remove` (control) | 573.1 | 606.8 | 1.10×, 1.14×, 0.98×, 0.89× |
| `remove!` (control) | 522.7 | 600.0 | 0.45×, 1.00×, 1.02×, 0.78× |
| `html_escape_once` (control) | 2,130.7 | 2,260.9 | 1.05×, 1.01×, 0.94×, 0.86× |
| `truncate_words` | 2,527.2 | 704.0 | 3.75×, 4.10×, 3.03×, 3.44× |
| `truncate_bytes` | 33,587.0 | 1,358.7 | 45.10×, 22.37×, 23.56×, 36.81× |
| `squish` | 9,983.7 | 2,095.2 | 4.82×, 3.77×, 5.35×, 4.22× |
| `squish!` | 9,469.4 | 2,303.4 | 4.83×, 3.88×, 3.71×, 4.32× |
| `strip_heredoc` | 19,026.5 | 2,566.5 | 6.76×, 7.58×, 7.26×, 7.63× |
| `blank?` (control) | 237.2 | 353.5 | 0.82×, 1.14×, 0.97×, 0.56× |
| `xml_name_escape` (control) | 472.7 | 463.4 | 0.58×, 0.94×, 1.01×, 1.09× |
| `json_escape` (control) | 3,873.0 | 3,604.4 | 1.10×, 1.04×, 1.08×, 0.99× |
| `unwrapped_html_escape` (control) | 193.7 | 219.3 | 0.84×, 0.88×, 1.12×, 0.97× |
| `html_escape` (control) | 321.0 | 358.4 | 0.42×, 0.84×, 1.19×, 0.95× |
| `present?` (control) | 155.9 | 158.2 | 0.99×, 0.91×, 1.02×, 1.50× |
| `presence` (control) | 282.7 | 289.8 | 1.00×, 0.97×, 1.05×, 0.91× |
| `indent` | 14,386.6 | 2,641.0 | 6.28×, 4.39×, 4.84×, 6.09× |
| `indent!` | 13,982.6 | 3,045.8 | 4.99×, 4.45×, 4.49×, 5.78× |
| `truncate_bytes_unicode` | 4,145.5 | 1,242.3 | 4.64×, 4.32×, 2.67×, 2.64× |
| `issue_card` | 13,268.9 | 4,939.3 | 2.62×, 1.65×, 2.80×, 2.72× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,308.2 | 3,408.5 | 3.07×, 1.69×, 3.45×, 1.38× |
| `singularize` | 10,973.7 | 3,551.5 | 4.79×, 3.55×, 2.62×, 2.34× |
| `tableize` | 24,454.0 | 6,217.6 | 4.47×, 4.05×, 3.17×, 3.47× |
| `classify` | 15,345.6 | 6,542.3 | 1.72×, 2.88×, 2.59×, 2.57× |
| `dasherize` (control) | 1,391.7 | 876.9 | 1.29×, 0.98×, 2.42×, 2.95× |
| `underscore` | 7,029.4 | 3,087.8 | 2.09×, 1.23×, 2.72×, 2.44× |
| `camelize` | 1,959.6 | 2,654.2 | 0.66×, 0.53×, 0.79×, 0.72× |
| `humanize` | 2,565.5 | 2,719.1 | 0.69×, 0.73×, 1.03×, 0.93× |
| `titleize` | 18,212.7 | 2,591.3 | 11.80×, 4.62×, 8.44×, 5.92× |
| `parameterize` (control) | 2,451.0 | 2,264.3 | 1.12×, 1.03×, 2.03×, 1.30× |
| `truncate` (control) | 700.0 | 233.5 | 5.59×, 0.11×, 0.50×, 8.42× |
| `remove` (control) | 1,006.7 | 798.9 | 2.04×, 0.89×, 1.05×, 1.14× |
| `remove!` (control) | 1,430.5 | 1,007.1 | 0.79×, 1.18×, 0.86×, 3.72× |
| `html_escape_once` (control) | 3,740.8 | 3,719.3 | 0.85×, 0.40×, 1.16×, 0.94× |
| `truncate_words` | 2,687.6 | 2,307.2 | 1.23×, 2.63×, 1.18×, 1.01× |
| `truncate_bytes` | 36,239.1 | 2,624.3 | 16.58×, 11.61×, 13.80×, 13.64× |
| `squish` | 10,524.1 | 4,011.4 | 2.16×, 2.67×, 2.85×, 2.98× |
| `squish!` | 10,525.8 | 4,058.8 | 2.79×, 2.09×, 3.17×, 2.41× |
| `strip_heredoc` | 7,422.7 | 5,053.3 | 1.34×, 1.26×, 2.08×, 1.53× |
| `blank?` (control) | 105.2 | 90.6 | 1.19×, 1.01×, 1.35×, 0.99× |
| `xml_name_escape` (control) | 229.9 | 233.1 | 0.91×, 1.30×, 0.98×, 0.77× |
| `json_escape` (control) | 4,575.2 | 4,464.3 | 0.88×, 0.93×, 1.52×, 0.99× |
| `unwrapped_html_escape` (control) | 452.1 | 597.5 | 0.67×, 1.31×, 0.46×, 0.80× |
| `html_escape` (control) | 1,865.2 | 501.0 | 1.88×, 7.43×, 5.85×, 0.96× |
| `present?` (control) | 86.0 | 148.2 | 1.48×, 0.18×, 0.70×, 0.99× |
| `presence` (control) | 701.9 | 342.4 | 8.14×, 0.10×, 1.71×, 8.43× |
| `indent` | 31,326.8 | 5,140.5 | 6.06×, 4.73×, 7.07×, 6.00× |
| `indent!` | 31,581.6 | 3,744.4 | 7.96×, 6.65×, 8.98×, 10.41× |
| `truncate_bytes_unicode` | 5,934.0 | 2,704.9 | 2.36×, 1.50×, 2.45×, 2.15× |
| `issue_card` | 35,134.6 | 13,288.9 | 1.64×, 3.46×, 2.43×, 2.90× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

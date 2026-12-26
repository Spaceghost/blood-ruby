# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 13.03× | 2.13× | 1.79× |
| `pluralize` | 6.64× | 2.35× | 2.57× |
| `singularize` | 7.81× | 2.89× | 2.30× |
| `tableize` | 6.14× | 2.44× | 3.38× |
| `classify` | 5.80× | 2.45× | 1.64× |
| `dasherize` | 1.12× | — | — |
| `underscore` | 4.40× | 1.56× | 2.97× |
| `camelize` | 4.44× | 1.29× | 1.27× |
| `humanize` | 5.75× | 2.18× | — |
| `titleize` | 13.66× | 4.91× | 7.56× |
| `parameterize` | 6.46× | 1.66× | — |
| `truncate` | 1.32× | — | — |
| `remove` | 4.79× | — | — |
| `remove!` | 3.15× | — | — |
| `html_escape_once` | 2.59× | — | — |
| `truncate_words` | 40.48× | 3.79× | — |
| `truncate_bytes` | 192.80× | 39.25× | 10.76× |
| `squish` | 8.95× | 4.24× | 1.99× |
| `squish!` | 7.86× | 3.36× | 2.53× |
| `strip_heredoc` | 15.97× | 9.67× | 1.85× |
| `blank?` | 2.33× | — | — |
| `xml_name_escape` | 4.08× | — | — |
| `json_escape` | 2.17× | — | — |

Rails still implements `tableize` and `classify`. They can benefit indirectly when the adapter accelerates the inflection methods they call. The `issue_card` row combines five calls to make a slug, a three-word summary, a field label and a model title. That synthetic workload excludes HTML rendering and database queries.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The destructive `squish!` test includes a fresh copy on both sides.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,664.2 | 1,305.2 | 6.66×, 6.57×, 6.65×, 6.69× |
| `singularize` | 10,174.8 | 1,303.3 | 7.98×, 7.93×, 7.56×, 7.81× |
| `tableize` | 10,567.0 | 1,722.1 | 6.25×, 6.11×, 6.12×, 6.15× |
| `classify` | 11,858.8 | 2,044.9 | 5.87×, 5.81×, 5.72×, 5.80× |
| `dasherize` | 214.9 | 191.9 | 1.12×, 1.12×, 1.21×, 1.07× |
| `underscore` | 1,562.0 | 355.0 | 4.41×, 4.34×, 4.52×, 4.29× |
| `camelize` | 1,913.0 | 430.6 | 4.52×, 4.30×, 4.37×, 4.64× |
| `humanize` | 2,339.6 | 407.1 | 5.70×, 5.51×, 5.80×, 5.85× |
| `titleize` | 6,099.4 | 446.6 | 14.15×, 13.40×, 13.69×, 13.62× |
| `parameterize` | 2,396.5 | 371.2 | 6.51×, 6.41×, 6.44×, 6.43× |
| `truncate` | 239.8 | 182.0 | 1.28×, 1.36×, 1.52×, 1.27× |
| `remove` | 1,053.0 | 219.8 | 4.80×, 4.71×, 4.91×, 4.65× |
| `remove!` | 955.0 | 302.9 | 3.41×, 2.97×, 3.31×, 3.01× |
| `html_escape_once` | 3,842.0 | 1,480.6 | 2.64×, 2.59×, 2.55×, 2.59× |
| `truncate_words` | 8,130.4 | 200.8 | 40.36×, 40.94×, 41.01×, 38.29× |
| `truncate_bytes` | 32,077.6 | 166.4 | 194.09×, 196.90×, 190.58×, 169.73× |
| `squish` | 12,186.8 | 1,361.3 | 8.95×, 8.98×, 8.92×, 8.94× |
| `squish!` | 12,098.9 | 1,539.0 | 8.03×, 7.90×, 7.76×, 7.78× |
| `strip_heredoc` | 18,470.6 | 1,156.4 | 16.26×, 16.09×, 16.08×, 15.41× |
| `blank?` | 200.3 | 86.1 | 2.33×, 2.47×, 2.32×, 2.16× |
| `xml_name_escape` | 421.2 | 103.3 | 4.06×, 4.09×, 4.12×, 4.01× |
| `json_escape` | 4,718.4 | 2,175.1 | 2.11×, 2.19×, 2.18×, 2.18× |
| `issue_card` | 25,805.0 | 1,980.5 | 12.98×, 12.49×, 13.36×, 12.87× |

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
| `issue_card` | 67.14 | 6.00 |

## JRuby

`jruby 10.1.3.1 (4.0.9) 2026-12-03 6335ea54ea OpenJDK 64-Bit Server VM 21.0.13.1+2-LTS on 21.0.13.1+2-LTS +indy +jit [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 9,563.0 | 4,063.8 | 2.32×, 2.31×, 2.29×, 2.58× |
| `singularize` | 11,675.7 | 4,036.0 | 3.51×, 2.65×, 3.16×, 2.73× |
| `tableize` | 11,828.3 | 4,851.0 | 2.01×, 2.93×, 2.09×, 2.94× |
| `classify` | 13,428.5 | 5,473.3 | 2.10×, 2.74×, 2.23×, 2.94× |
| `dasherize` (control) | 191.6 | 189.1 | 1.06×, 1.04×, 0.72×, 1.08× |
| `underscore` | 1,162.4 | 745.5 | 1.85×, 0.97×, 1.53×, 1.49× |
| `camelize` | 1,717.3 | 1,335.2 | 1.08×, 2.31×, 3.03×, 1.19× |
| `humanize` | 1,996.0 | 914.3 | 2.09×, 1.43×, 1.95×, 2.44× |
| `titleize` | 4,756.7 | 967.9 | 3.18×, 4.79×, 5.24×, 5.47× |
| `parameterize` | 2,156.3 | 1,299.6 | 1.37×, 1.27×, 2.18×, 2.24× |
| `truncate` (control) | 153.6 | 261.7 | 1.17×, 0.37×, 0.40×, 0.92× |
| `remove` (control) | 558.4 | 573.2 | 0.96×, 0.93×, 0.98×, 0.99× |
| `remove!` (control) | 597.2 | 587.9 | 0.96×, 0.95×, 1.65×, 1.08× |
| `html_escape_once` (control) | 2,202.1 | 2,231.7 | 1.04×, 0.88×, 1.06×, 0.97× |
| `truncate_words` | 2,529.6 | 667.4 | 3.60×, 3.89×, 3.73×, 1.99× |
| `truncate_bytes` | 31,062.1 | 791.4 | 42.86×, 32.14×, 23.70×, 44.33× |
| `squish` | 9,115.6 | 2,147.7 | 4.67×, 3.92×, 3.91×, 4.74× |
| `squish!` | 9,110.6 | 2,714.9 | 3.52×, 2.58×, 4.46×, 3.59× |
| `strip_heredoc` | 20,971.3 | 2,167.9 | 10.18×, 10.48×, 8.40×, 9.43× |
| `blank?` (control) | 156.9 | 157.1 | 1.00×, 1.00×, 0.74×, 1.07× |
| `xml_name_escape` (control) | 484.4 | 462.7 | 1.09×, 1.00×, 3.02×, 1.04× |
| `json_escape` (control) | 3,848.6 | 3,475.6 | 0.90×, 1.16×, 1.40×, 1.05× |
| `issue_card` | 13,446.4 | 6,302.7 | 2.86×, 2.74×, 1.76×, 1.75× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `pluralize` | 8,213.0 | 3,189.6 | 4.91×, 1.84×, 2.14×, 1.97× |
| `singularize` | 9,798.7 | 4,262.2 | 2.51×, 3.46×, 1.84×, 1.71× |
| `tableize` | 23,343.0 | 6,908.2 | 2.13×, 3.85×, 3.07×, 3.45× |
| `classify` | 10,892.0 | 6,624.2 | 2.16×, 1.60×, 2.10×, 1.29× |
| `dasherize` (control) | 1,795.2 | 822.2 | 0.82×, 1.00×, 2.24×, 2.74× |
| `underscore` | 7,227.6 | 2,435.4 | 4.13×, 2.28×, 3.68×, 3.88× |
| `camelize` | 3,740.6 | 2,937.7 | 0.67×, 1.51×, 3.35×, 1.15× |
| `humanize` (control) | 2,847.4 | 3,892.9 | 0.49×, 2.38×, 0.58×, 0.87× |
| `titleize` | 20,600.6 | 2,723.8 | 6.99×, 8.58×, 4.31×, 9.18× |
| `parameterize` (control) | 1,757.9 | 1,636.3 | 1.37×, 0.76×, 1.18×, 0.97× |
| `truncate` (control) | 668.1 | 1,015.7 | 0.56×, 0.27×, 0.53×, 10.12× |
| `remove` (control) | 1,252.5 | 1,216.7 | 0.56×, 0.76×, 1.79×, 0.98× |
| `remove!` (control) | 1,155.7 | 1,078.2 | 0.95×, 1.43×, 0.65×, 1.05× |
| `html_escape_once` (control) | 3,890.8 | 3,365.1 | 0.93×, 1.43×, 0.94×, 1.90× |
| `truncate_words` (control) | 2,921.5 | 2,578.9 | 1.03×, 3.46×, 1.12×, 1.06× |
| `truncate_bytes` | 35,304.7 | 3,280.3 | 11.23×, 12.60×, 7.18×, 10.98× |
| `squish` | 8,728.8 | 4,396.5 | 2.33×, 1.96×, 1.66×, 1.98× |
| `squish!` | 9,199.1 | 3,640.3 | 3.01×, 2.38×, 2.81×, 2.05× |
| `strip_heredoc` | 7,660.3 | 4,141.7 | 1.84×, 1.69×, 2.09×, 1.98× |
| `blank?` (control) | 433.3 | 100.0 | 4.33×, 4.33×, 0.39×, 4.62× |
| `xml_name_escape` (control) | 225.5 | 247.8 | 0.97×, 0.97×, 17.96×, 0.05× |
| `json_escape` (control) | 4,606.1 | 3,995.6 | 1.17×, 1.02×, 0.95×, 2.51× |
| `issue_card` | 31,710.1 | 17,684.9 | 1.54×, 1.39×, 1.93×, 1.92× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

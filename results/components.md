# ActiveSupport 8.1.4.1 component benchmarks

These measurements isolate individual methods using Redmine 6.1.7 fixtures. See the [separate Redmine test](redmine.md) for full Rails requests.

Each number is stock time divided by adapter time on the same runtime. **Higher is faster.** An em dash means the default adapter leaves the method with Rails on that runtime.

| Operation | CRuby | JRuby | TruffleRuby |
| --- | ---: | ---: | ---: |
| `issue_card` | 13.40× | 2.79× | 1.94× |
| `underscore` | 4.47× | 1.81× | 2.66× |
| `camelize` | 4.53× | 1.99× | — |
| `humanize` | 5.68× | 1.94× | 1.84× |
| `titleize` | 13.64× | 5.08× | 7.54× |
| `parameterize` | 6.32× | 2.21× | — |
| `truncate_words` | 41.17× | 3.57× | — |
| `truncate_bytes` | 163.03× | 43.31× | 10.68× |
| `squish` | 10.31× | 4.08× | 1.92× |
| `squish!` | 8.89× | 4.46× | 2.27× |
| `strip_heredoc` | 8.73× | 7.95× | 1.41× |
| `blank?` | 2.32× | — | — |
| `xml_name_escape` | 4.06× | — | — |
| `json_escape` | 2.12× | — | — |

The `issue_card` row is a synthetic composition of five calls. It makes a slug, a three-word summary, a field label and a model title. It does not render HTML or query a database.

## Inputs and timing

Model paths, class names, issue subjects, attribute names and multiline fixture records come from Redmine's `app/models` and `test/fixtures/issues.yml`. We read the fixture as text. The JSON test encodes the records before timing. The byte test allows 96 bytes per record. The destructive `squish!` test includes a fresh copy on both sides.

Host CPU was Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz. We ran 4 pairs of fresh processes in alternating order with 7 samples of at least 16,000 operations per method per process. Each pair used the same shuffled order. We divide the medians of the per-process medians. The input and result digests must match in every process across engines. Timings include garbage collection and exclude loading, warmup and the output checks. JIT compilation and system load can still affect the results. Compare stock and adapter columns within each engine.

The engine tables include **controls**. These use the Rails implementation in both processes, with the other selected methods enabled in the adapter process. They show the variability of short operations, especially on the JIT runtimes. Ratios below one mean the adapter process was slower.

## CRuby

`ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]`

CPU affinity `1-3` with at least 16,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `underscore` | 1,550.4 | 346.8 | 4.65×, 4.43×, 4.35×, 4.42× |
| `camelize` | 1,899.2 | 419.6 | 4.59×, 4.47×, 4.43×, 4.54× |
| `humanize` | 2,356.5 | 415.0 | 5.84×, 5.57×, 5.61×, 5.62× |
| `titleize` | 5,993.3 | 439.2 | 14.04×, 13.62×, 13.66×, 13.55× |
| `parameterize` | 2,380.3 | 376.7 | 6.44×, 6.28×, 6.19×, 6.37× |
| `truncate_words` | 8,036.5 | 195.2 | 41.83×, 40.53×, 40.42×, 41.48× |
| `truncate_bytes` | 31,895.4 | 195.6 | 167.76×, 162.06×, 164.49×, 158.57× |
| `squish` | 11,982.3 | 1,161.8 | 10.22×, 10.38×, 10.32×, 10.34× |
| `squish!` | 11,972.4 | 1,346.5 | 8.90×, 8.86×, 8.88×, 9.11× |
| `strip_heredoc` | 18,411.6 | 2,109.0 | 8.92×, 8.56×, 8.66×, 8.85× |
| `blank?` | 200.8 | 86.7 | 2.32×, 2.33×, 2.31×, 2.31× |
| `xml_name_escape` | 417.4 | 102.7 | 4.09×, 3.95×, 4.08×, 4.05× |
| `json_escape` | 4,665.5 | 2,204.0 | 2.10×, 2.11×, 2.10×, 2.20× |
| `issue_card` | 25,547.7 | 1,905.9 | 13.74×, 13.15×, 13.43×, 13.46× |

### CRuby allocations per operation

We divide the change in `GC.stat(:total_allocated_objects)` by the number of calls. This includes the common benchmark loop. Ruby's counter excludes memory directly allocated outside the Ruby heap.

| Workload | Stock | Adapter |
| --- | ---: | ---: |
| `underscore` | 4.63 | 1.00 |
| `camelize` | 9.40 | 1.00 |
| `humanize` | 10.96 | 1.00 |
| `titleize` | 23.48 | 1.00 |
| `parameterize` | 6.00 | 1.00 |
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
| `underscore` | 1,204.3 | 666.7 | 1.88×, 1.70×, 1.00×, 2.22× |
| `camelize` | 1,572.2 | 788.4 | 1.92×, 2.04×, 1.79×, 2.28× |
| `humanize` | 1,925.5 | 990.1 | 1.92×, 1.29×, 2.06×, 2.00× |
| `titleize` | 4,579.7 | 902.3 | 5.42×, 4.98×, 4.95×, 5.31× |
| `parameterize` | 2,133.7 | 964.2 | 2.21×, 2.11×, 2.21×, 2.25× |
| `truncate_words` | 2,478.2 | 694.7 | 1.87×, 3.78×, 3.73×, 3.72× |
| `truncate_bytes` | 33,194.8 | 766.5 | 34.75×, 49.25×, 40.09×, 46.76× |
| `squish` | 9,776.7 | 2,393.6 | 3.33×, 4.66×, 4.83×, 3.63× |
| `squish!` | 9,941.4 | 2,227.4 | 4.52×, 4.24×, 5.00×, 3.58× |
| `strip_heredoc` | 20,306.4 | 2,555.2 | 7.15×, 8.99×, 7.16×, 8.95× |
| `blank?` (control) | 228.5 | 466.8 | 1.13×, 0.21×, 0.50×, 1.95× |
| `xml_name_escape` (control) | 486.0 | 462.8 | 1.26×, 1.09×, 0.99×, 0.62× |
| `json_escape` (control) | 3,260.8 | 3,154.8 | 1.01×, 1.10×, 1.04×, 1.02× |
| `issue_card` | 13,195.1 | 4,722.6 | 2.76×, 3.01×, 2.82×, 2.58× |

## TruffleRuby

`truffleruby 40.1.1 (2026-12-04), like ruby 4.0.10, GraalVM CE Native [x86_64-linux]`

CPU affinity `1-3` with at least 100,000 warmup calls per workload.

| Workload | Stock ns | Adapter ns | Paired ratios |
| --- | ---: | ---: | --- |
| `underscore` | 7,291.0 | 2,737.2 | 2.11×, 5.02×, 3.28×, 2.32× |
| `camelize` (control) | 1,845.3 | 2,092.4 | 0.93×, 0.86×, 0.76×, 3.61× |
| `humanize` | 5,441.1 | 2,959.8 | 0.67×, 1.65×, 2.63×, 1.34× |
| `titleize` | 20,357.1 | 2,698.8 | 9.17×, 8.27×, 5.49×, 7.04× |
| `parameterize` (control) | 1,336.6 | 1,712.6 | 0.84×, 0.96×, 0.72×, 0.84× |
| `truncate_words` (control) | 2,360.4 | 2,349.9 | 1.02×, 0.96×, 1.25×, 0.93× |
| `truncate_bytes` | 34,696.9 | 3,248.7 | 10.44×, 11.21×, 10.76×, 9.85× |
| `squish` | 8,963.8 | 4,679.6 | 2.02×, 1.82×, 2.49×, 1.84× |
| `squish!` | 9,043.6 | 3,988.1 | 2.30×, 2.30×, 2.26×, 2.27× |
| `strip_heredoc` | 8,596.6 | 6,088.0 | 3.06×, 0.86×, 1.86×, 1.06× |
| `blank?` (control) | 294.2 | 423.9 | 1.09×, 0.06×, 18.71×, 0.18× |
| `xml_name_escape` (control) | 365.3 | 237.0 | 1.71×, 1.01×, 5.19×, 0.98× |
| `json_escape` (control) | 4,590.9 | 4,832.7 | 0.97×, 0.92×, 0.98×, 0.88× |
| `issue_card` | 30,242.9 | 15,556.2 | 1.92×, 1.64×, 2.01×, 2.28× |

[Raw samples and gem checksums](components.json) · [Reproduce the runs](../docs/components.md)

import {historyData, componentHistory} from './adapter-history.js'

// Each notch marks the median of one fresh process. Compute each mark
// from the raw samples, using the same aggregation as compare-components.py.
const $ = id => document.getElementById(id)
const engines = {ruby:'CRuby', jruby:'JRuby', truffleruby:'TruffleRuby'}
// Keep method names searchable. Distinguish the inputs behind the variants.
const labels = {
  issue_card: 'Issue card · 5 calls',
  interpolate: 'I18n · issue update',
  interpolate_notice: 'I18n · error notice',
  interpolate_long: 'I18n · long bulletin',
  to_query: 'to_query · nested',
  to_query_flat: 'to_query · flat',
  to_query_namespace: 'to_query · namespace',
  transliterate_ascii: 'transliterate · ASCII',
  transliterate_decomposed: 'transliterate · NFD',
  transliterate_long: 'transliterate · 6 titles',
  parameterize_unicode: 'parameterize · Unicode',
  parameterize_long: 'parameterize · 6 titles',
  tidy_bytes: 'tidy_bytes · ASCII',
  tidy_bytes_unicode: 'tidy_bytes · UTF-8',
  tidy_bytes_repair: 'tidy_bytes · repair',
  tidy_bytes_force: 'tidy_bytes · force',
  truncate_words_omission: 'truncate_words · ellipsis',
  truncate_words_separator: 'truncate_words · paths',
  truncate_words_long: 'truncate_words · 50 words',
  truncate_bytes_no_omission: 'truncate_bytes · no suffix',
  truncate_bytes_marker: 'truncate_bytes · two dots',
  truncate_bytes_unicode: 'truncate_bytes · emoji',
  xml_name_escape_unicode: 'xml_name_escape · Unicode',
  truncate_separator: 'truncate · word boundary',
  truncate_unicode: 'truncate · Unicode'
}
const descriptions = {
  interpolate: 'Fill in the issue number and author in a Redmine notification, including names like José and 早川.',
  interpolate_notice: 'Insert the count, total and issue numbers into a Redmine error message.',
  interpolate_long: 'Format a longer bulletin with repeated issue updates, errors, author names and escaped percent signs.',
  stringify_keys: 'Copy a flat issue hash and turn its symbol keys into strings.',
  symbolize_keys: 'Copy a flat issue hash and turn its string keys into symbols.',
  deep_dup: 'Copy a nested issue while keeping mutable strings and arrays independent.',
  to_query: 'Encode a nested issue as Rails query parameters, with sorted keys and escaped brackets.',
  to_query_flat: 'Encode a flat set of issue fields as a query string.',
  to_query_namespace: 'Encode all fields below a shared namespace, with nested keys and arrays.',
  transliterate_ascii: 'Use the 14 original ASCII issue subjects as a control.',
  transliterate: 'Convert multilingual labels and issue subjects with the current I18n rules.',
  transliterate_decomposed: 'Combine accents and transliterate issue subjects prepared in Unicode NFD.',
  transliterate_long: 'Transliterate a digest of six multilingual issue subjects with decomposed accents.',
  parameterize_unicode: 'Turn issue subjects with multilingual labels into URL slugs.',
  parameterize_long: 'Turn six multilingual subjects with decomposed accents into one URL slug.',
  deep_stringify_keys: 'Turn symbol keys into strings inside nested issue fields, arrays, tracker data and labels.',
  deep_symbolize_keys: 'Turn string keys into symbols inside nested issue fields, arrays, tracker data and labels.',
  issue_card: 'Five calls format an issue’s URL slug, three-word preview, field label and model title. For example, humanize turns assigned_to_id into “Assigned to”.',
  pluralize: 'Make Redmine model paths plural with the default English inflections.',
  singularize: 'Convert plural table names back to singular names.',
  tableize: 'Rails converts constants to table names. The adapter accelerates the calls to underscore and pluralize.',
  classify: 'Rails derives model constants from table names. The adapter accelerates singularize. CRuby and JRuby also use its camelize implementation.',
  dasherize: 'Replace underscores with dashes in model paths.',
  truncate: 'Shorten issue subjects to 20 characters including the omission.',
  remove: 'Remove spaces from each issue subject.',
  'remove!': 'Copy each issue subject, then remove spaces in place.',
  html_escape_once: 'Escape HTML in issue records while preserving existing entities.',
  underscore: 'Convert model constants to underscored paths.',
  camelize: 'Build class names from model paths.',
  humanize: 'Turn database field names into labels.',
  titleize: 'Write model names as titles, including the case and word breaks.',
  parameterize: 'Turn issue subjects into URL slugs.',
  truncate_words: 'Shorten issue subjects to three words.',
  indent: 'Indent each nonempty line of a Redmine issue record by two spaces.',
  'indent!': 'Copy each multiline record, then indent it in place.',
  unwrapped_html_escape: 'Check issue subjects for HTML characters before Rails wraps them.',
  html_escape: 'Escape each issue subject and let Rails mark the result safe.',
  'present?': 'Rails checks each fixture value using the accelerated blank? method.',
  presence: 'Rails returns the original value when present and nil otherwise.',
  tidy_bytes: 'Pass Redmine issue subjects through the Rails text cleanup used by ERB.',
  tidy_bytes_unicode: 'Check already valid issue subjects prefixed with 更新 · and keep their UTF-8 text.',
  tidy_bytes_repair: 'Repair two Windows-1252 quotation marks around each UTF-8 issue subject.',
  tidy_bytes_force: 'Reinterpret every byte of a quoted issue subject as Windows-1252.',
  truncate_words_omission: 'Keep three words from each issue subject with a single ellipsis character.',
  truncate_words_separator: 'Keep the first two path components of a model name with / as the separator.',
  truncate_words_long: 'Shorten each multiline issue record to 50 words with an ellipsis.',
  truncate_bytes_no_omission: 'Limit each multiline record to 96 bytes without a suffix.',
  truncate_bytes_marker: 'Fit the Unicode issue subject and two dots in 18 bytes without splitting the emoji.',
  truncate_bytes_unicode: 'Limit issue subjects prefixed with 更新 👩🏽‍💻 · to 18 bytes. The cut falls inside a joined emoji.',
  truncate_bytes: 'Limit each multiline issue record to 96 bytes with a UTF-8 ellipsis.',
  squish: 'Collapse runs of whitespace in multiline issue records.',
  'squish!': 'Make a fresh copy of each issue record and collapse its whitespace in place.',
  strip_heredoc: 'Remove shared indentation from the fixture records.',
  'blank?': 'Check field values for empty strings and whitespace.',
  xml_name_escape: 'Check issue field names for use as XML names.',
  xml_name_escape_unicode: 'Escape a field name, a multiplication sign and an issue title as one XML name.',
  truncate_separator: 'Shorten titles to 20 characters at a space with an ellipsis.',
  truncate_unicode: 'Cut a record with a Japanese prefix to 80 characters at a space.',
  json_escape: 'Escape JSON strings made from the issue records.'
}

function median(values) {
  const sorted = [...values].sort((a,b)=>a-b)
  const half = Math.floor(sorted.length/2)
  return sorted.length%2 ? sorted[half] : (sorted[half-1]+sorted[half])/2
}

function trace(name, values, limit, units) {
  const node = document.createElement('div')
  node.className = 'assay-track'
  const label = document.createElement('div')
  const amount = document.createElement('b')
  amount.textContent = units(median(values))
  label.append(name, amount)
  const svg = document.createElementNS('http://www.w3.org/2000/svg','svg')
  svg.setAttribute('viewBox','0 0 800 42')
  svg.setAttribute('preserveAspectRatio','none')
  svg.setAttribute('aria-hidden','true')
  const position = n => 800 * n / limit
  function path(d, type) {
    const part = document.createElementNS(svg.namespaceURI,'path')
    part.setAttribute('d',d)
    part.setAttribute('class',type)
    svg.append(part)
    return part
  }
  path('M0 18 H800', 'track')
  path('M0 18 H'+position(median(values)), 'fill')
  values.forEach((v, index)=>{
    const x = position(v)
    const mark = path(`M${x} 35 l3 -5 v10 h-6 v-10 z`,'mark')
    const title = document.createElementNS(svg.namespaceURI,'title')
    title.textContent = `Process ${index+1} · ${units(v)}`
    mark.append(title)
  })
  node.append(label, svg)
  return node
}

// These are the inputs and return values whose digests are in each run.
// Changing examples leaves the timing for the full batch in view.
function issueExamples(rows, query, share) {
  const panel = $('issue-calls')
  if (!rows || !rows.inputs.length) return () => null
  const total = rows.inputs.length
  const selected = Number(query.get('card'))
  const deepLink = Number.isInteger(selected) && selected > 0 && selected <= total
  let n = deepLink ? selected - 1 : Math.min(10, total - 1)
  const pad = number => String(number).padStart(2, '0')
  function draw() {
    const [title, field, model] = rows.inputs[n]
    const code = [
      ['URL slug', title, '.parameterize'],
      ['Preview', title, '.truncate_words(3)'],
      ['Field label', field, '.humanize'],
      ['Model title', model, '.camelize.titleize']
    ]
    $('issue-index').textContent = 'Example ' + pad(n+1) + ' / ' + pad(total)
    $('issue-lines').replaceChildren(...code.map(([name, input, calls], i) => {
      const line = document.createElement('div')
      const label = document.createElement('span')
      label.className = 'micro'
      label.textContent = name
      const ruby = document.createElement('code')
      const suffix = document.createElement('span')
      suffix.textContent = calls
      ruby.append(JSON.stringify(input), document.createElement('wbr'), suffix)
      const output = document.createElement('samp')
      output.textContent = rows.outputs[n][i]
      line.append(label, ruby, output)
      return line
    }))
  }
  draw()
  panel.open = deepLink
  panel.addEventListener('toggle', share)
  for (const [id, step] of [['issue-prev', -1], ['issue-next', 1]]) {
    $(id).addEventListener('click', () => {
      n = (n + step + total) % total
      draw()
      share()
    })
  }
  return () => panel.open ? n + 1 : null
}

function chart(data, history, cards) {
  const selector = $('assay-op')
  const buttons = document.querySelectorAll('[data-host]')
  const query = new URLSearchParams(location.search)
  const link = $('assay-share')
  let host = 'ruby'
  const example = issueExamples(cards, query, share)
  function share() {
    const target = new URL(location.pathname, location.origin)
    target.search = new URLSearchParams({engine:host, workload:selector.value})
    if (selector.value === 'issue_card' && example()) target.searchParams.set('card', example())
    target.hash = 'activesupport'
    link.href = target
  }
  function show() {
    const results = data[host]
    const method = selector.value
    const row = results.summary[method]
    const medians = mode => results.samples.filter(sample=>sample.mode===mode)
      .map(sample=>median(sample.jobs[method].ns)/row.operations)
    const stock = medians('stock')
    const blood = medians('adapter')
    const limit = Math.max(...stock,...blood)*1.04
    const units = n => limit>2000 ? (n/1000).toFixed(2)+' µs' : n.toFixed(1)+' ns'
    const version = results.ruby.split(' ')[1]
    $('assay-host').textContent = engines[host]+' '+version+' / AS '+results.active_support
    $('assay-ratio').textContent = (median(stock)/median(blood)).toFixed(2)+'×'
    $('assay-description').textContent = descriptions[method]
    componentHistory(history, results, method)
    $('assay-max').textContent = units(limit)
    $('assay-traces').replaceChildren(trace('Rails',stock,limit,units),trace('Rails + gem',blood,limit,units))
    const ratios = stock.map((value, i) => value / blood[i])
    const wins = ratios.filter(ratio => ratio > 1).length
    const spread = Math.min(...ratios).toFixed(2)+'× to '+Math.max(...ratios).toFixed(2)+'×'
    const inputs = method==='issue_card'
      ? `We used ${row.inputs} Redmine issue titles. Times cover all five calls for one card.`
      : `We used ${row.inputs} inputs based on Redmine data.`
    $('assay-method').textContent = `The gem was faster in ${wins} of ${ratios.length} pairs (${spread}). ${inputs} Each mark shows one process with ${results.rounds} samples. Bars show medians. These timings exclude page rendering.`
    if (host==='ruby') {
      $('assay-method').textContent += ' Allocations per operation (Rails / Rails + gem) '+
        row.stock_allocations.toFixed(2)+' / '+row.adapter_allocations.toFixed(2)+'.'
    }
    $('issue-calls').hidden = !cards || method !== 'issue_card'
    share()
  }
  function select(engine, previous = selector.value) {
    host = engine
    for (const btn of buttons) btn.setAttribute('aria-pressed',String(btn.dataset.host===engine))
    const enabled = Object.keys(data[engine].summary).filter(name=>name!=='issue_card' && data[engine].summary[name].enabled)
    const options = ['issue_card',...enabled].map(name=>new Option(labels[name] || name, name))
    selector.replaceChildren(...options)
    selector.value = enabled.includes(previous) ? previous : 'issue_card'
    show()
  }
  for (const btn of buttons) btn.addEventListener('click',()=>select(btn.dataset.host))
  selector.addEventListener('change',show)
  const engine = query.get('engine')
  select(Object.hasOwn(engines,engine) ? engine : host, query.get('workload'))
  document.querySelector('.assay').hidden = false
}

async function load() {
  const examples = fetch('/blood-ruby/results/issue-cards.json')
    .then(r => r.ok ? r.json() : null).catch(() => null)
  const response = await fetch('/blood-ruby/results/components.json')
  if (!response.ok) throw new Error('Missing component report')
  chart(await response.json(), await historyData, await examples)
}

for (const copy of document.querySelectorAll('#gems [data-copy], #activesupport [data-copy]')) {
  if (!navigator.clipboard) continue
  const source = $(copy.dataset.copy)
  const label = copy.textContent
  copy.hidden = false
  copy.addEventListener('click',async()=>{
    try {
      await navigator.clipboard.writeText(source.textContent+'\n')
      copy.textContent = 'Copied'
    } catch {
      const range = document.createRange()
      range.selectNodeContents(source)
      const selection = getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      copy.textContent = 'Selected for copying'
    }
    setTimeout(()=>{copy.textContent=label},2000)
  })
}
export const ready = load().catch(()=>{
  const panel = document.querySelector('.assay')
  panel.textContent = 'Open the method report below for timings and samples.'
  panel.hidden = false
})

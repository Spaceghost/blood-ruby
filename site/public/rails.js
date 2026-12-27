import {historyData, pageHistory} from './adapter-history.js'

// Keep application tests, direct VM measurements and component replays distinct.
const $ = id => document.getElementById(id)
const number = n => n.toLocaleString('en-US')
const fixed = (n, digits=2) => n.toFixed(digits)
const names = {
  permissions: 'Permissions', diff: 'Diff + patch', grouping: 'Grouping',
  text: 'Text filters', keys: 'Nested keys', concern: 'Concern', inflector: 'Rails inflector', sorting: 'Issue sorting'
}
const modes = [...document.querySelectorAll('[data-rails]')]

function row(label, a, b, digits, ratio=false) {
  const tr = document.createElement('tr')
  const th = document.createElement('th')
  th.scope = 'row'
  th.textContent = label
  tr.append(th)
  for (const value of [a,b]) {
    const cell = document.createElement('td')
    cell.textContent = fixed(value,digits)
    const bar = document.createElement('progress')
    bar.max = Math.max(a,b) || 1
    bar.value = value
    bar.setAttribute('aria-hidden','true')
    cell.append(bar)
    tr.append(cell)
  }
  if (ratio) {
    const cell = document.createElement('td')
    const change = ratio==='change'
    cell.textContent = change ? (b>a?'+':'')+fixed(100*(b/a-1),1)+'%' : fixed(b/a)+'×'
    if (change) cell.classList.add(b>a?'higher':'lower')
    cell.title = change ? 'Change in time from the previous release' : 'blood-ruby time / CRuby time'
    tr.append(cell)
  }
  return tr
}

function loadStatus(test, title) {
  if (test.match) return title+' passed.'
  const missing = test.error.match(/cannot load such file -- (\S+)/)
  return title+(missing ? ' stops at the missing '+missing[1]+' library.' : ' is still blocked. '+test.error)
}

async function render() {
  const response = await fetch('/blood-ruby/results/redmine.json')
  if (!response.ok) throw new Error('Could not load the Redmine report')
  const data = await response.json()
  const history = await historyData
  const {tests, parser, versions, summary} = data
  const {direct, requests, replay} = summary
  document.querySelector('[data-rails="cpu"]').hidden = !direct.diff.ruby.cpu_us
  const checks = tests.adapter
  const cruby = versions.ruby.split(' ')[1]
  const configs = [...document.querySelectorAll('[data-config]')]
  const configNames = {adapter: 'Full adapter', text: 'No YAML patch', yaml: 'YAML only'}
  const stock = requests.stock.six_pages_ms
  const diff = time => 100*(time/stock-1)
  const signed = n => (n>0?'+':'')+fixed(n,1)+'%'
  const query = new URLSearchParams(location.search)
  let selected = configs.find(btn=>btn.dataset.config===query.get('config'))?.dataset.config || 'adapter'
  $('rail-stock-time').textContent = fixed(stock,2)+' ms'
  for (const button of configs) {
    const key = button.dataset.config
    button.querySelector('span').textContent = fixed(requests[key].six_pages_ms,2)+' ms'
    button.onclick = () => {
      selected = key
      update('pages')
    }
  }
  const labels = {redmine:'Redmine', activesupport:'ActiveSupport', railties:'Railties', installed_gems:'Installed gems (including Rails)'}
  $('rails-label').textContent = `${data.utc.slice(0,10)} UTC / Redmine ${versions.redmine.split('.stable')[0]} / Rails ${versions.rails} / CRuby ${cruby} / SQLite ${versions.sqlite}`
  $('parser-summary').textContent = 'Ruby files compiled by the VM — ' + Object.entries(parser)
    .map(([key, p])=>`${labels[key]||key} ${p.blood_ruby}/${p.ruby}`).join(', ')+'.'
  const load = data.load
  const notes = [loadStatus(load.active_support,'ActiveSupport with all core extensions'),
    loadStatus(load.rails_stack,'Rails validation, caching, request parsing and type casts with the map adapter'),
    loadStatus(load.redmine,'Stock app boot')]
  if (load.redmine_map) notes.push(loadStatus(load.redmine_map,'Boot with the opt-in concurrent map adapter'))
  notes.push(loadStatus(load.inflector,'The Rails inflector'))
  if (load.gzip) notes.push(loadStatus(load.gzip,'The 11,000-byte ActiveSupport gzip round trip'))
  if (load.rouge) notes.push(loadStatus(load.rouge,'Ruby highlighting with Rouge'))
  $('load-summary').textContent = notes.join(' ')
  const comparison = data.inflections
  if (comparison && data.installed) {
    $('load-summary').textContent += ` Blood Ruby matched ${number(comparison.comparisons)} inflector results per mode and all ${number(data.installed.observations)} checks with the installed adapter.`
  }
  if (data.locales && data.decimal) {
    $('load-summary').textContent += ` The two engines agreed on ${number(data.locales.values)} values from ${number(data.locales.files)} locale files and ${number(data.decimal.rows)} rows of BigDecimal ${data.decimal.version} results.`
  }
  $('adapter-summary').textContent = `Stock CRuby and CRuby with the adapter each ran ${number(checks.tests)} Redmine tests and ${number(checks.assertions)} assertions. Both had zero failures, zero errors and ${checks.skipped.length} skips.`
  $('page-summary').textContent = `The median for six pages went from ${fixed(stock,1)} ms on stock CRuby to ${fixed(requests.adapter.six_pages_ms,1)} ms with the full adapter (${signed(diff(requests.adapter.six_pages_ms))}). Select Pages to isolate the YAML change.`

  const directButtons = [...document.querySelectorAll('[data-direct]')]
  let selection = directButtons.find(btn=>btn.dataset.direct===query.get('against'))?.dataset.direct || 'stock'
  let currentMode
  for (const button of directButtons) button.onclick=()=>{
    selection = button.dataset.direct
    update(currentMode)
  }
  function update(mode) {
    currentMode = mode
    const adapter = selection==='adapter'
    const cpu = mode==='cpu'
    const vm = mode==='fresh' || mode==='warm' || cpu
    const previous = vm && selection==='previous'
    for (const button of directButtons) button.setAttribute('aria-pressed', button.dataset.direct===selection)
    for (const btn of modes) btn.setAttribute('aria-pressed', btn.dataset.rails === mode)
    $('rail-configs').hidden = mode!=='pages'
    let kicker, figure, caption, unit, task, note, rows
    const component = mode==='replay'||mode==='pages'||mode==='tags'
    $('rail-direct').hidden = !vm
    $('rail-ratio').textContent = previous?'Change':'Time ratio'
    $('rail-base').textContent = previous?'v0.11':'CRuby'
    $('rail-ratio').hidden = component
    $('rail-values').closest('table').classList.toggle('direct',!component)
    if (mode==='replay') {
      const sample = replay.underscore
      kicker = 'CRuby + Blood / underscore'
      figure = fixed(sample.speedup)+'×'
      caption = `Stock time ÷ adapter time for ${number(sample.calls)} calls traced during Redmine boot and first requests.`
      unit = 'Median ns per call'
      task = 'Method'
      rows = Object.entries(replay).map(([name,r])=>row(name,r.stock.ns,r.adapter.ns,1))
      note = `Real inputs, replayed in order. Seven samples of at least 20,000 calls each. Output hashes matched. The adapter also passed ${number(data.comparisons)} comparisons against ActiveSupport.`
    } else if (mode==='api') {
      const api = summary.controller
      const current = api['blood-ruby'].call_us
      const reference = api.ruby.call_us
      const sample = data.samples.controller
      kicker = 'Rails JSON / time vs CRuby'
      figure = fixed(current/reference)+'×'
      caption = 'A fresh Rack request goes through ActionController::Metal. Both engines returned HTTP 200 and identical JSON for issue 42.'
      task = 'Timer'
      rows = [row('Wall',reference,current,2,true)]
      if (api.ruby.cpu_us) rows.push(row('CPU',api.ruby.cpu_us,api['blood-ruby'].cpu_us,2,true))
      unit = 'Median µs per request'
      note = `Each call parses a nested query, sends JSON and checks the response. There is no database, template or Redmine boot. Blood Ruby preloads RubyGems, Monitor and its map adapter. Each engine ran in four processes, each with ${sample.warmup} warmups and ${sample.rounds} groups of ${sample.iterations} requests. Neither uses the ActiveSupport accelerator.`
    } else if (mode==='tags') {
      const tags = summary.attributes
      kicker = 'CRuby + Blood / HTML attributes'
      figure = fixed(tags.tags.speedup)+'×'
      caption = `Stock time ÷ time with just tag_options enabled. Blood handled ${number(tags.hits)} of ${number(tags.calls)} attribute lists captured across six Redmine pages. Rails handled the rest.`
      task = 'Selection'
      rows = [row('Tags only',tags.stock.ns,tags.tags.ns,1),row('Full adapter',tags.stock.ns,tags.adapter.ns,1)]
      unit = 'Median ns per attribute list'
      note = `The same options ran through all three configurations in all six orders. Rendered bytes and HTML safety matched. Ruby objects per call were ${fixed(tags.stock.allocations)} on stock Rails, ${fixed(tags.tags.allocations)} with tags alone and ${fixed(tags.adapter.allocations)} with the full adapter.`
    } else if (mode==='pages') {
      for (const button of configs) button.setAttribute('aria-pressed', button.dataset.config===selected)
      const run = requests[selected]
      kicker = configNames[selected]+' / six pages'
      figure = signed(diff(run.six_pages_ms))
      caption = 'Change in median time versus stock CRuby. Lower is faster. Select a configuration above to compare the same six routes.'
      unit = 'Median ms per request'
      task = 'Route'
      rows = Object.entries(requests.stock.pages).map(([name,r])=>row(name,r.ms,run.pages[name].ms,2))
      rows.push(row('Six pages',stock,run.six_pages_ms,2))
      const processes = run.process_medians_ms.length
      const changes = data.request_cycles?.map(({six_pages_ms: ms}) => signed(100*(ms[selected]/ms.stock-1)))
      if (changes?.length) caption += ' Individual runs changed by '+changes.join(' / ')+'.'
      note = `Each configuration ran ${processes*7} requests per route in ${processes} processes. We rotated the order across all ${processes*4} processes. Status, title and tag structure matched. In an untimed round, ${run.yaml.dumps} YAML outputs matched byte for byte. Calls to require("stringio") during those dumps went from ${requests.stock.yaml.stringio_requires} to ${run.yaml.stringio_requires}.`
    } else {
      const fresh = mode==='fresh'
      const metric = fresh?'process_ms':cpu?'cpu_us':'call_us'
      const engine = adapter?'blood-ruby+adapter':'blood-ruby'
      const focus = adapter?'inflector':'diff'
      const sample = direct[focus][engine][metric]
      const baseline = previous?'previous':'ruby'
      const stock = direct[focus][baseline][metric]
      const scale = fresh?'ms':'µs'
      kicker = names[focus]+' / time vs CRuby'
      figure = fixed(sample/stock)+'×'
      caption = `blood-ruby${adapter?' with the adapter':''} took ${fixed(sample,3)} ${scale} ${fresh?'from launch to exit':'per call after warmup'}. CRuby took ${fixed(stock,3)} ${scale}.`
      unit = fresh?'Median ms per process':cpu?'Main thread CPU µs per call':'Median wall µs per call'
      task = 'Ruby code'
      if (adapter) {
        const bare = direct[focus]['blood-ruby'][metric]
        caption += ` The standalone VM took ${fixed(bare,3)} ${scale} without the adapter.`
      }
      if (previous) {
        kicker = names[focus]+' / 0.11 → 0.12'
        figure = signed(100*(sample/stock-1))
        caption = `Standalone Blood Ruby went from ${fixed(stock,3)} to ${fixed(sample,3)} ${scale} ${fresh?'per process':'per call'}. Both versions ran without the ActiveSupport accelerator.`
      }
      rows = Object.entries(direct).filter(([,r])=>r[engine]).map(([key,r])=>
        row(names[key]||key,r[baseline][metric],r[engine][metric],3,previous?'change':true))
      const samples = data.samples.direct[focus].processes[engine]
      note = (previous?'A negative change means less time. ':'Time ratio = blood-ruby time / CRuby time. Above 1× means blood-ruby took longer. ')+
        (adapter?'Only tests run with the adapter are shown. ':'')+
        (cpu?`Median CPU time across ${samples.cpu_ns.length} processes after warmup. Includes the checks between loops and excludes time waiting to run.`:fresh?`${samples.process_ns.length} timed processes per runtime include parsing and loading the original files.`:`${samples.loops_ns.length} timed loops per runtime after loading the files and warming up with ten calls in each process.`)+
        ' The same Ruby code produced identical answers.'+(previous?'':' CRuby ran with automatic RubyGems loading disabled.')
    }
    $('rail-kicker').textContent = kicker
    $('rail-figure').textContent = figure
    $('rail-figure').classList.toggle('lower',previous && figure.startsWith('-'))
    $('rail-caption').textContent = caption
    $('rail-units').textContent = unit+' · lower is faster'
    $('rail-task').textContent = task
    $('rail-engine').textContent = mode==='pages'?configNames[selected]:component?'+ Adapter':previous?'v0.12':vm&&adapter?'VM + adapter':'blood-ruby'
    $('rail-values').replaceChildren(...rows)
    $('rail-note').textContent = note
    if (mode === 'pages') pageHistory(history, data, selected)
    else $('page-history').hidden = true
    const target = new URL(location.pathname, location.origin)
    target.searchParams.set('rails',mode)
    if (vm) target.searchParams.set('against',selection)
    if (mode==='pages') target.searchParams.set('config',selected)
    target.hash = 'rails'
    $('rails-share').href = target
    $('rails-share').hidden = false
  }
  modes.forEach(button=>button.onclick=()=>update(button.dataset.rails))
  update(modes.find(btn=>!btn.hidden && btn.dataset.rails===query.get('rails'))?.dataset.rails || 'replay')
  document.querySelector('.rail-metrics').hidden = false
}

export const ready=render().catch(()=>{
  $('rail-note').textContent = 'Timings are unavailable here. The full report and data are on GitHub.'
})

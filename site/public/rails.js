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
    cell.textContent = fixed(b/a)+'×'
    cell.title = 'blood-ruby time / CRuby time'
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
  const {tests, parser, versions, summary} = data
  const {direct, requests, replay} = summary
  const checks = tests.adapter
  const cruby = versions.ruby.split(' ')[1]
  const configs = [...document.querySelectorAll('[data-config]')]
  const configNames = {adapter: 'Full adapter', text: 'No YAML patch', yaml: 'YAML only'}
  const stock = requests.stock.six_pages_ms
  const diff = time => 100*(time/stock-1)
  const signed = n => (n>0?'+':'')+fixed(n,1)+'%'
  let selected = 'adapter'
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
  const notes = [loadStatus(load.redmine,'Stock app boot')]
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
  let adapter = false
  let currentMode
  for (const button of directButtons) button.onclick=()=>{
    adapter = button.dataset.direct==='adapter'
    update(currentMode)
  }
  function update(mode) {
    currentMode = mode
    for (const button of directButtons) button.setAttribute('aria-pressed', (button.dataset.direct==='adapter')===adapter)
    for (const btn of modes) btn.setAttribute('aria-pressed', btn.dataset.rails === mode)
    $('rail-configs').hidden = mode!=='pages'
    let kicker, figure, caption, unit, task, note, rows
    const component = mode==='replay'||mode==='pages'
    $('rail-direct').hidden = component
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
      const metric = fresh?'process_ms':'call_us'
      const engine = adapter?'blood-ruby+adapter':'blood-ruby'
      const focus = adapter?'inflector':'diff'
      const sample = direct[focus][engine][metric]
      const stock = direct[focus].ruby[metric]
      const scale = fresh?'ms':'µs'
      kicker = names[focus]+' / time vs CRuby'
      figure = fixed(sample/stock)+'×'
      caption = `blood-ruby${adapter?' with the adapter':''} took ${fixed(sample,3)} ${scale} ${fresh?'from launch to exit':'per call after warmup'}. CRuby took ${fixed(stock,3)} ${scale}.`
      unit = fresh?'Median ms per process':'Median µs per call'
      task = 'Workload'
      if (adapter) {
        const bare = direct[focus]['blood-ruby'][metric]
        caption += ` The standalone VM took ${fixed(bare,3)} ${scale} without the adapter.`
      }
      rows = Object.entries(direct).filter(([,r])=>r[engine]).map(([key,r])=>
        row(names[key]||key,r.ruby[metric],r[engine][metric],3,true))
      note = 'Time ratio = blood-ruby time / CRuby time. Above 1× means blood-ruby took longer. '+
        (adapter?'Only workloads measured with the adapter are shown. ':'')+
        (fresh?'Nine timed processes per runtime include parsing and loading the original files.':'18 timed loops per runtime after loading the files and warming up with ten calls.')+
        ' The same Ruby code produced identical answers. CRuby ran with automatic RubyGems loading disabled.'
    }
    $('rail-kicker').textContent = kicker
    $('rail-figure').textContent = figure
    $('rail-caption').textContent = caption
    $('rail-units').textContent = unit+' · lower is faster'
    $('rail-task').textContent = task
    $('rail-engine').textContent = mode==='pages'?configNames[selected]:component?'+ Adapter':adapter?'VM + adapter':'blood-ruby'
    $('rail-values').replaceChildren(...rows)
    $('rail-note').textContent = note
  }
  modes.forEach(button=>button.onclick=()=>update(button.dataset.rails))
  update('replay')
  document.querySelector('.rail-metrics').hidden = false
}

export const ready=render().catch(()=>{
  $('rail-note').textContent = 'Timings are unavailable here. The full report and data are on GitHub.'
})

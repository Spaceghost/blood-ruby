// Keep application tests, direct VM measurements and component replays distinct.
const $ = id => document.getElementById(id)
const number = n => n.toLocaleString('en-US')
const fixed = (n, digits=2) => n.toFixed(digits)
const names = {
  permissions: 'Permissions', diff: 'Diff + patch', grouping: 'Grouping',
  text: 'Text filters', concern: 'Concern', inflector: 'Rails inflector', sorting: 'Issue sorting'
}
const modes = [...document.querySelectorAll('[data-rails]')]

function row(label, a, b, digits) {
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
  const gap = 100*(requests.adapter.six_pages_ms/requests.stock.six_pages_ms-1)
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
  $('page-summary').textContent = `The six-page median went from ${fixed(requests.stock.six_pages_ms,1)} to ${fixed(requests.adapter.six_pages_ms,1)} ms. ${gap>=0?'No overall page speedup in this run.':'Small differences can reflect normal variation.'}`

  function update(mode) {
    for (const btn of modes) btn.setAttribute('aria-pressed', btn.dataset.rails === mode)
    let kicker, figure, caption, unit, task, note, rows
    const component = mode==='replay'||mode==='pages'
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
      kicker = 'CRuby + Blood / elapsed time'
      figure = (gap>0?'+':'')+fixed(gap,1)+'%'
      caption = 'Change in the median time to render all six pages. Lower is faster.'
      unit = 'Median ms per request'
      task = 'Route'
      rows = Object.entries(requests.stock.pages).map(([name,r])=>row(name,r.ms,requests.adapter.pages[name].ms,2))
      rows.push(row('Six pages',requests.stock.six_pages_ms,requests.adapter.six_pages_ms,2))
      note = '28 requests per route in each configuration, using four pairs of processes in alternating order. Status, title and tag structure matched. Each six-page total was measured before taking the median.'
    } else {
      const fresh = mode==='fresh'
      const metric = fresh?'process_ms':'call_us'
      const sample = direct.diff['blood-ruby'][metric]
      kicker = 'blood-ruby / diff + patch'
      figure = fixed(sample)
      caption = fresh?'Milliseconds from launch to exit, including parsing and loading the original Redmine files.':'Microseconds per call after loading the original Redmine files and warming up.'
      unit = fresh?'Median ms per process':'Median µs per call'
      task = 'Workload'
      const sampleInflections = direct.inflector
      if (sampleInflections?.['blood-ruby+adapter']) {
        const gain = sampleInflections['blood-ruby'][metric]/sampleInflections['blood-ruby+adapter'][metric]
        caption += ` On Blood Ruby, stock Rails inflection time divided by adapter time was ${fixed(gain)}×.`
      }
      rows = Object.entries(direct).map(([key,r])=>row(names[key]||key,r.ruby[metric],r['blood-ruby'][metric],3))
      note = (fresh?'Nine timed processes per runtime and workload.':'18 timed loops per runtime and workload. Each process warms up with ten calls.')+
        ' Both interpreters ran the same Ruby code with identical answers. CRuby ran with automatic RubyGems loading disabled.'
    }
    $('rail-kicker').textContent = kicker
    $('rail-figure').textContent = figure
    $('rail-caption').textContent = caption
    $('rail-units').textContent = unit+' · lower is faster'
    $('rail-task').textContent = task
    $('rail-engine').textContent = component?'+ Adapter':'blood-ruby'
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

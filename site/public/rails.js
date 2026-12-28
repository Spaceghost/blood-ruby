import {historyData, pageHistory} from './adapter-history.js'

// Keep application tests, direct VM measurements and component replays distinct.
const $ = id => document.getElementById(id)
const number = n => n.toLocaleString('en-US')
const fixed = (n, digits=2) => n.toFixed(digits)
const signed = n => Math.abs(n)<.05?'0.0%':(n>0?'+':'')+fixed(n,1)+'%'
const names = {
  permissions: 'Permissions', diff: 'Diff + patch', grouping: 'Grouping',
  text: 'Text filters', keys: 'Nested keys', concern: 'Concern', inflector: 'Rails inflector', sorting: 'Issue sorting'
}
const tasks = {
  permissions: 'Look up allowed actions, check two read permissions and list available project modules.',
  diff: 'Compare two word lists for an issue update. Apply the patch to the original list.',
  text: 'Remove indentation and collapse whitespace in a multiline project note.',
  keys: 'Convert nested keys in an issue to strings and back to symbols, then check the result.',
  grouping: 'Group 14 issue IDs into rows of four with padding and rows of five without it.',
  concern: 'Build a ticket and format its label using methods from an ActiveSupport concern.',
  inflector: 'Run underscore, tableize, classify and titleize on model and field names.'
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
    const percent = 100*(b/a-1)
    cell.textContent = change ? signed(percent) : fixed(b/a)+'×'
    if (change && Math.abs(percent)>=.05) cell.classList.add(b>a?'higher':'lower')
    cell.title = change ? 'Change from the previous release' : 'Blood Ruby / CRuby'
    tr.append(cell)
  }
  return tr
}

function loadStatus(test, title) {
  if (test.match) return title+' passed.'
  const missing = test.error.match(/cannot load such file -- (\S+)/)
  return title+(missing ? ' stops at the missing '+missing[1]+' library.' : ' is still blocked. '+test.error)
}

function warmMedian(run, metric) {
  const routes = Object.values(run[metric])
  const times = routes[0].map((_,i)=>routes.reduce((sum,r)=>sum+r[i],0)).sort((a,b)=>a-b)
  const mid = Math.floor(times.length/2)
  return times.length%2 ? times[mid] : (times[mid-1]+times[mid])/2
}

async function render() {
  const get = async name => {
    const response = await fetch('/blood-ruby/results/'+name+'.json')
    if (!response.ok) throw new Error('Could not load '+name)
    return response.json()
  }
  const [data, pages, suite, history] = await Promise.all([get('redmine'),get('pages'),get('redmine-vm'),historyData])
  if (pages.sha256['bin/blood-ruby']!==data.sha256 || suite.inputs_sha256['/blood-ruby/blood-ruby']!==data.sha256 ||
      pages.sha256.previous!==data.previous.sha256 || pages.sha256.fixtures!==suite.inputs_sha256['db/blood_ruby.sqlite3'])
    throw new Error('Redmine reports cover different builds')
  const {tests, parser, versions, summary} = data
  const {direct, requests, replay} = summary
  document.querySelector('[data-rails="cpu"]').hidden = !direct.diff.ruby.cpu_us
  const checks = tests.adapter
  const cruby = versions.ruby.split(' ')[1]
  const currentVersion = pages.summary['blood-ruby'].version.split(' ')[1].replace(/\.0$/, '')
  const priorVersion = pages.summary.previous.version.split(' ')[1].replace(/\.0$/, '')
  const configs = [...document.querySelectorAll('[data-config]')]
  const configNames = {adapter: 'Full adapter', text: 'No YAML patch', yaml: 'YAML only'}
  const stock = requests.stock.six_pages_ms
  const diff = time => 100*(time/stock-1)
  const query = new URLSearchParams(location.search)
  const timers = [...document.querySelectorAll('[data-page-timer]')]
  let timer = timers.find(btn=>btn.dataset.pageTimer===query.get('timer'))?.dataset.pageTimer || 'wall'
  for (const button of timers) button.onclick=()=>{
    timer = button.dataset.pageTimer
    update('app')
  }
  const testsVM = suite.results['blood-ruby']
  $('vm-tests').textContent = 'Blood Ruby and CRuby ran the same '+number(testsVM.tests)+' tests with '+number(testsVM.assertions)+' assertions in '+Object.keys(suite.suites).length+' Redmine files. Both had '+testsVM.failures+' failures, '+testsVM.errors+' errors and '+testsVM.skipped.length+' skips. The tests cover controllers, models, pagination and exports.'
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
  $('rails-label').textContent = `${data.utc.slice(0,10)} UTC / Redmine ${versions.redmine.split('.stable')[0]} / Rails ${versions.rails} / CRuby ${cruby} with SQLite ${pages.summary.cruby.sqlite} / Blood Ruby ${pages.summary['blood-ruby'].version.split(' ')[1]} with SQLite ${pages.summary['blood-ruby'].sqlite}`
  $('parser-summary').textContent = 'Ruby files compiled by the VM — ' + Object.entries(parser)
    .map(([key, p])=>`${labels[key]||key} ${p.blood_ruby}/${p.ruby}`).join(', ')+'.'
  const load = data.load
  const notes = [loadStatus(load.active_support,'ActiveSupport with all core extensions'),
    loadStatus(load.rails_stack,'Rails validation, caching, request parsing and type casts'),
    loadStatus(load.redmine,'Redmine boot without native adapters')]
  notes.push('The VM handles synchronized reads in concurrent-ruby 1.3.8 automatically.')
  if (load.redmine_without_map) notes.push(loadStatus(load.redmine_without_map,'Boot with both native adapters and the map fix disabled'))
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
  $('page-summary').textContent = `The median for six pages went from ${fixed(stock,1)} ms on stock CRuby to ${fixed(requests.adapter.six_pages_ms,1)} ms with the full adapter (${signed(diff(requests.adapter.six_pages_ms))}). The YAML change alone took ${fixed(requests.yaml.six_pages_ms,1)} ms. The other changes together took ${fixed(requests.text.six_pages_ms,1)} ms.`

  const directButtons = [...document.querySelectorAll('[data-direct]')]
  let selection = directButtons.find(btn=>btn.dataset.direct===query.get('against'))?.dataset.direct || 'stock'
  let selectedTask = query.get('task')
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
    const app = mode==='app'
    const previous = (vm || app) && selection==='previous'
    for (const button of directButtons) {
      const key = button.dataset.direct
      button.hidden = app && key==='adapter'
      if (key==='stock') button.textContent = app?'vs CRuby':'VM only'
      if (key==='previous') button.textContent = priorVersion+' vs '+currentVersion
      button.setAttribute('aria-pressed', key===(app && !previous?'stock':selection))
    }
    for (const btn of modes) btn.setAttribute('aria-pressed', btn.dataset.rails === mode)
    $('rail-configs').hidden = mode!=='pages'
    $('rail-timers').hidden = mode!=='app'
    for (const button of timers) button.setAttribute('aria-pressed', button.dataset.pageTimer===timer)
    $('rail-data').href = '/blood-ruby/results/'+(mode==='app'?'pages':'redmine')+'.json'
    let kicker, figure, caption, unit, task, note, rows, focus
    const component = mode==='replay'||mode==='pages'||mode==='tags'
    $('rail-direct').hidden = !(vm || app)
    $('rail-ratio').textContent = previous?'Change':mode==='app'&&timer==='memory'?'RSS ratio':'Time ratio'
    $('rail-base').textContent = previous?'v'+priorVersion:'CRuby'
    $('rail-ratio').hidden = component
    $('rail-values').closest('table').classList.toggle('direct',!component)
    if (mode==='app') {
      const ref = previous?pages.summary.previous:pages.summary.cruby
      const comparison = previous?priorVersion+' → '+currentVersion:'vs CRuby'
      const display = previous?'change':true
      const blood = pages.summary['blood-ruby']
      const memory = timer==='memory'
      const metric = timer==='cpu'?'cpu_ns':'ns'
      const left = ref[metric]
      const right = blood[metric]
      const ratio = memory?blood.peak_rss_kib/ref.peak_rss_kib:right.warm/left.warm
      figure = previous?signed(100*(ratio-1)):fixed(ratio)+'×'
      if (memory) {
        kicker = 'Peak resident memory / '+comparison
        unit = 'Median MiB per process'
        task = 'Scope'
        caption = 'Peak physical memory over the full process, from loading Rails through the final response. Shared pages count toward each process.'
        if (previous && Math.abs(100*(ratio-1))<.05)
          caption += ` The medians differed by ${number(Math.abs(blood.peak_rss_kib-ref.peak_rss_kib))} KiB, which rounds to 0.0%.`
        rows = [row('Peak RSS',ref.peak_rss_kib/1024,blood.peak_rss_kib/1024,1,display)]
      } else {
        const label = timer==='cpu'?'CPU':'wall'
        kicker = 'Six warm pages / '+label+' time '+comparison
        unit = 'Median '+label+' time in ms'
        task = 'Stage or page'
        caption = 'Blood Ruby served all six routes in '+fixed(right.warm/1e6,1)+' ms after warmup. CRuby took '+fixed(left.warm/1e6,1)+' ms. The totals use complete rounds of requests.'
        if (previous) {
          const lower = pages.runs['blood-ruby'].filter((run,i)=>
            warmMedian(run,metric)<warmMedian(pages.runs.previous[i],metric)).length
          caption = `Six warm requests went from ${fixed(left.warm/1e6,1)} to ${fixed(right.warm/1e6,1)} ms. ${currentVersion} used less ${label} time in ${lower} of ${pages.order.length} groups.`
        }
        rows = [['boot','Load Rails'],['first','First six'],['warm','Warm six']].map(([key,name])=>{
          const tr = row(name,left[key]/1e6,right[key]/1e6,1,display)
          tr.className = key==='warm'?'total':'stage'
          return tr
        })
        const routes = {'/':'Home','/login':'Login','/projects':'Projects','/issues':'Issue list','/issues/1':'Issue 1','/projects/ecookbook':'eCookbook'}
        for (const [path,elapsed] of Object.entries(left.routes)) {
          const tr = row(routes[path]||path,elapsed/1e6,right.routes[path]/1e6,2,display)
          tr.title = 'Warm GET '+path
          rows.push(tr)
        }
      }
      const responses = pages.order.flat().length * (pages.rounds+1) * Object.keys(left.routes).length
      note = (previous?'Negative means less ':'Above 1× means Blood Ruby used more ')+(memory?'memory':'time')+'. '+
        `All ${number(responses)} responses matched after normalizing random form names. CRuby and both Blood Ruby versions ran in all six orders. Each process used a private copy of the same SQLite database and served six pages once, then ${pages.rounds} more times. CRuby used SQLite ${pages.summary.cruby.sqlite} and both Blood Ruby builds used ${blood.sqlite}. The ActiveSupport accelerator was off.`
    } else if (mode==='issues') {
      const rates = data.database_summary
      const ref = rates.ruby
      const blood = rates['blood-ruby']
      const calls = data.database.issues
      kicker = 'Active Record / time vs CRuby'
      figure = fixed(blood.call_us/ref.call_us)+'×'
      caption = 'One Rack request joins three tables and returns the same four open issues as JSON. This test uses Redmine fixtures and local Rails models.'
      unit = 'Median ms per request'
      task = 'Timer'
      rows = [['Wall','call_us'],['CPU','cpu_us']].map(([name,key])=>row(name,ref[key]/1000,blood[key]/1000,3,true))
      note = 'The endpoint runs a read-only SQLite query. Both VMs checked HTTP status, content type and response bytes. Each ran '+calls.warm_order.length+' processes with '+calls.warmup+' warmups and '+calls.rounds+' groups of '+calls.iterations+' requests. This excludes app boot and HTML rendering.'
    } else if (mode==='replay') {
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
      note = `Each call parses a nested query and checks the response without a database, template or Redmine boot. Blood Ruby now loads Rails directly. Each engine ran in ${sample.warm_order.length} processes, each with ${sample.warmup} warmups and ${sample.rounds} groups of ${sample.iterations} requests. Neither uses the ActiveSupport accelerator.`
      if (api.previous) {
        note += ` Blood Ruby ${priorVersion} took ${fixed(api.previous.call_us)} µs. Wall time changed by ${signed(100*(current/api.previous.call_us-1))}.`
        if (api.previous.cpu_us && api['blood-ruby'].cpu_us)
          note += ` CPU time changed by ${signed(100*(api['blood-ruby'].cpu_us/api.previous.cpu_us-1))} from ${fixed(api.previous.cpu_us)} µs.`
      }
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
      const changes = data.request_cycles?.map(({six_pages_ms: ms})=>100*(ms[selected]/ms.stock-1))
      if (changes?.length) {
        const faster = changes.filter(delta=>delta<0).length
        const group = processes*4/changes.length
        caption += ' This selection was faster in '+faster+' of '+changes.length+' groups of '+group+' processes ('+changes.map(delta=>signed(delta)).join(', ')+').'
      }
      note = `Each configuration ran ${processes*7} requests per route in ${processes} processes. We rotated the order across all ${processes*4} processes. Status, title and tag structure matched. In an untimed round, ${run.yaml.dumps} YAML outputs matched byte for byte. Calls to require("stringio") during those dumps went from ${requests.stock.yaml.stringio_requires} to ${run.yaml.stringio_requires}.`
    } else {
      const fresh = mode==='fresh'
      const metric = fresh?'process_ms':cpu?'cpu_us':'call_us'
      const engine = adapter?'blood-ruby+adapter':'blood-ruby'
      const available = Object.keys(direct).filter(key=>direct[key][engine])
      focus = available.includes(selectedTask) ? selectedTask : adapter?'inflector':'diff'
      const sample = direct[focus][engine][metric]
      const baseline = previous?'previous':'ruby'
      const stock = direct[focus][baseline][metric]
      const scale = fresh?'ms':'µs'
      kicker = names[focus]+' / time vs CRuby'
      figure = fixed(sample/stock)+'×'
      caption = `blood-ruby${adapter?' with the adapter':''} took ${fixed(sample,3)} ${scale} ${fresh?'from launch to exit':'per call after warmup'}. CRuby took ${fixed(stock,3)} ${scale}.`
      unit = fresh?'Median ms per process':cpu?'Main thread CPU µs per call':'Median wall µs per call'
      task = 'Select a task'
      if (adapter) {
        const bare = direct[focus]['blood-ruby'][metric]
        caption += ` The standalone VM took ${fixed(bare,3)} ${scale} without the adapter.`
      }
      if (previous) {
        kicker = names[focus]+' / '+priorVersion+' → '+currentVersion
        figure = signed(100*(sample/stock-1))
        caption = `Standalone Blood Ruby went from ${fixed(stock,3)} to ${fixed(sample,3)} ${scale} ${fresh?'per process':'per call'}. Both versions ran without the ActiveSupport accelerator.`
      }
      caption = tasks[focus]+' '+caption
      rows = available.map(key=>{
        const r = direct[key]
        const tr = row(names[key],r[baseline][metric],r[engine][metric],3,previous?'change':true)
        const button = document.createElement('button')
        button.textContent = names[key]
        button.dataset.railTask = key
        button.setAttribute('aria-pressed',key===focus)
        button.onclick = () => {
          selectedTask = key
          update(mode)
          $('rail-values').querySelector('[aria-pressed="true"]').focus({preventScroll:true})
        }
        tr.cells[0].replaceChildren(button)
        return tr
      })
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
    $('rail-units').textContent = unit+(mode==='app' && timer==='memory'?' · lower uses less memory':' · lower is faster')
    $('rail-task').textContent = task
    $('rail-engine').textContent = mode==='pages'?configNames[selected]:component?'+ Adapter':previous?'v'+currentVersion:vm&&adapter?'VM + adapter':'Blood Ruby'
    $('rail-values').replaceChildren(...rows)
    $('rail-note').textContent = note+(mode==='app'&&timer==='memory'?'':' Bars compare times within each row.')
    if (mode === 'pages') pageHistory(history, data, selected)
    else $('page-history').hidden = true
    const target = new URL(location.pathname, location.origin)
    target.searchParams.set('rails',mode)
    if (vm) {
      target.searchParams.set('against',selection)
      target.searchParams.set('task',focus)
    }
    if (mode==='pages') target.searchParams.set('config',selected)
    if (app) {
      target.searchParams.set('timer',timer)
      if (previous) target.searchParams.set('against','previous')
    }
    target.hash = 'rails'
    $('rails-share').href = target
    $('rails-share').hidden = false
  }
  modes.forEach(button=>button.onclick=()=>update(button.dataset.rails))
  update(modes.find(btn=>!btn.hidden && btn.dataset.rails===query.get('rails'))?.dataset.rails || 'app')
  document.querySelector('.rail-metrics').hidden = false
}

export const ready=render().catch(()=>{
  $('rail-note').textContent = 'Timings are unavailable here. The full report and data are on GitHub.'
})

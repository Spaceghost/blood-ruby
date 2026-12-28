// Read the same raw observations used for the repository report.
const labels = {
  'blood-ruby': 'blood-ruby', cruby: 'CRuby', mruby: 'mruby', zruby: 'ZRuby'
}
const titles = {startup:'Startup', integers:'Integer loop', fibonacci:'Fibonacci', floats:'Mandelbrot',
  sieve:'Prime sieve', blocks:'Blocks', objects:'Object calls', hashes:'Hash keys', words:'Word count', allocations:'Arrays'}
const title = key => titles[key] || key
const work = {
  startup: 'Start a fresh process, parse a script, print 42 and exit.',
  integers: 'Sum one million successive integers in a while loop.',
  fibonacci: 'Compute fib(30) with two recursive calls per step.',
  floats: 'Count escape iterations across a fixed Mandelbrot grid.',
  sieve: 'Find all primes up to 100,000 with an array-backed sieve.',
  blocks: 'Filter, square and sum elements from a 100,000-item array.',
  objects: 'Call a method and update an instance variable 250,000 times.',
  hashes: 'Count 200,000 keys in 1,009 buckets, then check the distribution.',
  words: 'Split and count the words in 10,000 copies of a sentence.',
  allocations: 'Allocate 150,000 small arrays, retaining the most recent 128.'
}
const $ = id=>document.getElementById(id)
const select = $('sample')
const tabs = document.querySelectorAll('[data-metric]')
let metric = 'single', workload = 'startup', suite = 'all', clock = 'wall_ms'
const timers = document.querySelectorAll('[data-time-source]')
const median = list=>{
  const sorted = [...list].sort((a,b)=>a-b)
  return (sorted[Math.floor((sorted.length-1)/2)] + sorted[Math.floor(sorted.length/2)]) / 2
}

async function load(name) {
  const response = await fetch('/blood-ruby/results/'+name+'.json')
  if (!response.ok) throw new Error('Could not load '+name)
  return response.json()
}

// Keep the order in the raw files. Sorting either column here would
// turn pairs into independent ranks and obscure scheduler variation.
function showPairs(data, field, scale, units, label, fmt, pct, before, after) {
  const prev = data.previous.samples[workload][field]
  const curr = data.samples[workload]['blood-ruby'][field]
  const lower = curr.filter((n, i) => n < prev[i]).length
  const what = field === 'peak_kib' ? 'had lower peak memory' : field === 'cpu_ms' ? 'used less CPU time' : 'finished sooner'
  $('pair-count').textContent = after+' '+what+' in '+lower+' of '+prev.length+' pairs'
  $('pair-program').textContent = title(workload)+' · '+label+' · '+units
  $('pair-info').textContent = 'Each row compares two fresh processes on the same CPU. The releases took turns running first.'+
    (metric === 'batch' ? ' Times are divided by '+data.repeat+' repetitions.' : '')
  $('pair-before').textContent = before
  $('pair-after').textContent = after
  $('pair-data').href = '/blood-ruby/results/'+(metric === 'batch' ? 'batch' : 'single')+'.json'
  const marks = $('pair-marks')
  const rows = $('pair-rows')
  marks.replaceChildren()
  rows.replaceChildren()
  for (const [i, value] of curr.entries()) {
    const delta = 100*(value/prev[i]-1)
    const mark = document.createElement('i')
    mark.className = value === prev[i] ? 'same' : value > prev[i] ? 'more' : 'less'
    mark.title = 'Pair '+(i+1)+' · '+pct(delta)
    marks.append(mark)
    const row = rows.insertRow()
    const number = document.createElement('th')
    number.scope = 'row'
    number.textContent = i+1
    row.append(number)
    row.insertCell().textContent = i%2 ? before : after
    row.insertCell().textContent = fmt(prev[i]/scale)
    row.insertCell().textContent = fmt(value/scale)
    const change = row.insertCell()
    change.textContent = pct(delta)
    change.className = mark.className
  }
}

// Every pair was timed in the same run. Keep old results separate from
// the four-engine chart so one interpreter never appears to be two.
function changes(data, memory) {
  const section = $('release-delta')
  section.hidden = metric==='compat' || !data.previous
  $('paired-runs').hidden = section.hidden
  if (section.hidden) return
  const before = data.previous.version.split(' ')[1]
  const after = data.versions['blood-ruby'].split(' ')[1]
  const field = memory?'peak_kib':clock
  const scale = memory?1024:data.repeat
  const units = memory?'MiB':'ms'
  const label = memory?'peak memory':(clock==='cpu_ms'?'CPU':'Wall')+(metric==='batch'?' time per repetition':' time per process')
  const pct = n => Math.abs(n)<0.05?'0.0%':(n>0?'+':'')+n.toFixed(1)+'%'
  const fmt = n => n.toFixed(memory?2:3)
  const pairs = Object.entries(data.samples).map(([name,sample])=>{
    const old = median(data.previous.samples[name][field])/scale
    const now = median(sample['blood-ruby'][field])/scale
    return {name, old, now, delta:100*(now/old-1)}
  })
  const chosen = pairs.find(item=>item.name===workload)
  showPairs(data,field,scale,units,label,fmt,pct,before,after)
  const limit = Math.max(1,...pairs.map(item=>Math.abs(item.delta)))
  $('delta-version').textContent = 'Blood Ruby '+before+' → '+after
  $('delta-figure').textContent = pct(chosen.delta)
  $('delta-figure').classList.toggle('higher', chosen.delta>0)
  $('delta-task').textContent = title(workload)+' · '+label
  $('delta-values').textContent = fmt(chosen.old)+' → '+fmt(chosen.now)+' '+units
  $('delta-note').textContent = 'Both versions ran back to back, alternating which ran first. Left means less '+(memory?'memory.':'time.')+' Small differences may be noise.'
  const buttons = $('delta-series')
  if (!buttons.children.length) {
    for (const {name} of pairs) {
      const button = document.createElement('button')
      button.type = 'button'
      button.dataset.delta = name
      const track = document.createElement('span')
      track.setAttribute('aria-hidden','true')
      track.append(document.createElement('i'))
      const value = document.createElement('span')
      button.append(title(name), track, value)
      button.onclick=()=>{
        select.value = name
        select.onchange()
      }
      buttons.append(button)
    }
  }
  for (const {name,old,now,delta} of pairs) {
    const button = buttons.querySelector('[data-delta="'+name+'"]')
    button.setAttribute('aria-pressed', name===workload)
    button.title = fmt(old)+' → '+fmt(now)+' '+units
    button.classList.toggle('higher',delta>0)
    button.querySelector('i').style.width = (Math.abs(delta)*50/limit)+'%'
    button.lastChild.textContent = pct(delta)
  }
}

async function charts() {
  const [single,batch,checks] = await Promise.all(['single','batch','bootstrap'].map(load))
  const query = new URLSearchParams(location.search)
  if ([...tabs].some(btn=>btn.dataset.metric===query.get('metric'))) metric = query.get('metric')
  if (Object.hasOwn(single.samples, query.get('program'))) workload = query.get('program')
  if (Object.hasOwn(checks.suites, query.get('suite'))) suite = query.get('suite')
  if (query.get('clock')==='cpu') clock = 'cpu_ms'
  const total = Object.values(checks.suites).reduce((sum,suite)=>sum+suite.cases,0)
  const repo = 'https://github.com/Spaceghost/blood-ruby'
  const passed = checks.totals['blood-ruby'].pass
  $('run-label').textContent = single.utc.slice(0,10)+' UTC / Linux / '+single.architecture+' / '+passed+' of '+total+' selected Ruby tests passed'
  $('bootstrap-summary').textContent = 'This build passed '+passed+' of '+total+' selected CRuby bootstrap cases. The selection covers ten files and only a small part of the language.'
  function update() {
    const tests = metric==='compat', memory = metric==='rss', repeated = metric==='batch'
    const data = repeated?batch:single
    $('time-source').hidden = tests || memory
    for (const btn of timers) btn.setAttribute('aria-pressed', btn.dataset.timeSource===clock)
    changes(data, memory)
    const target = new URL(location.pathname, location.origin)
    target.search = new URLSearchParams(tests?{metric,suite}:{metric,program:workload})
    if (!tests && !memory && clock==='cpu_ms') target.searchParams.set('clock','cpu')
    target.hash = 'compare'
    $('comparison-share').href = target
    $('comparison-share').hidden = false
    $('try-program').hidden = tests
    if (!tests) {
      const play = new URL(target)
      play.hash = 'play'
      $('try-program').href = play
    }
    const film = new URL('/blood-ruby/live.html',location.origin)
    if (!tests) film.search = target.search
    $('benchmark-film').href = film
    film.searchParams.set('compare','releases')
    $('release-film').href = film
    const sample = checks.suites[suite]
    const maxTests = sample?.cases ?? total
    const stats = Object.keys(labels).map(name=>{
      if (tests) return sample ? sample.passed[name] : checks.totals[name].pass
      const measurements = data.samples[workload][name]
      if (memory) return median(measurements.peak_kib)/1024
      return median(measurements[clock])/data.repeat
    })
    const max = tests ? maxTests : Math.max(...stats)
    $('runtimes').replaceChildren()
    Object.entries(labels).forEach(([id,name],i)=>{
      const version = (tests ? checks : data).versions[id]
      const revision = id==='zruby' && version.match(/\b([\da-f]{7,40})\)/i)
      const row = document.createElement('div')
      const label = document.createElement('span')
      const sub = document.createElement('small')
      const value = document.createElement('span')
      const bar = document.createElement('progress')
      label.textContent = name
      sub.textContent = revision ? revision[1].slice(0,7) : version.split(' ')[1]
      sub.title = version
      label.append(sub)
      value.textContent = tests ? stats[i]+' / '+maxTests : stats[i].toFixed(memory ? 2 : 3)
      bar.max = max || 1
      bar.value = stats[i]
      bar.setAttribute('aria-hidden','true')
      row.append(label,bar,value)
      $('runtimes').append(row)
    })
    $('units').textContent = tests ? 'Passed / selected · higher is better' :
      memory ? 'Median peak memory · MiB · lower is better' :
      (clock==='cpu_ms'?'Median CPU time':'Median wall time')+(repeated?' per repetition':' per process')+' · ms · lower is better'
    $('desc').textContent = tests ? 'Top-level assert_equal cases with literal strings. Output and exit status must match CRuby.' :
      repeated && workload==='startup' ? 'Start once and print 42 '+data.repeat+' times. This row shares startup across all repetitions.' : work[workload]
    $('program').textContent = tests ? 'View extractor ↗' : 'View '+workload+'.rb ↗'
    $('program').href = repo+'/blob/v'+data.versions['blood-ruby'].split(' ')[1]+'/'+(tests?'tools/bootstrap_cases.rb':'bench/'+workload+'.rb')
    const note = tests ? 'These '+total+' bootstrap cases guided development. This selection covers ten files and excludes most library behavior. It cannot establish full Ruby compatibility.' :
      memory ? 'Median of '+data.rss_runs+' separate GNU time runs. Includes the VM, libraries, code and heap.' :
      'Median of '+data.runs+' fresh processes with '+(repeated?data.repeat+' repetitions in each, divided by '+data.repeat+'.':'one execution each.')+
      (clock==='cpu_ms'?' User and system CPU time in the Ruby process. Excludes time waiting to run.':
        ' Wall time includes launch, parsing, output, exit and time waiting to run.')+' No JIT.'
    $('method').textContent = note+(tests?'':' '+data.os+' · '+data.cpu_model+' · '+data.utc.slice(0,10)+' UTC.')
  }
  function choose(next) {
    metric = next
    tabs.forEach(btn=>btn.setAttribute('aria-pressed',btn.dataset.metric===metric))
    const tests = metric==='compat'
    select.labels[0].textContent = tests?'Suite':'Program'
    const keys = tests?['all',...Object.keys(checks.suites)]:Object.keys(single.samples)
    select.replaceChildren(...keys.map(key=>new Option(key==='all'?'All suites':tests?key:title(key),key)))
    select.value = tests?suite:workload
    update()
  }
  select.onchange=()=>{
    if (metric==='compat') suite = select.value
    else workload = select.value
    update()
  }
  for (const btn of timers) btn.onclick=()=>{
    clock=btn.dataset.timeSource
    update()
  }
  tabs.forEach(btn=>btn.onclick=()=>choose(btn.dataset.metric))
  choose(metric)
  document.querySelector('.plot').hidden = false
}
export const ready=charts().catch(()=>{
  tabs.forEach(btn=>btn.disabled=true)
  $('method').textContent='The chart data could not load. You can read the complete report on GitHub.'
})

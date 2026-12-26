// Read the same raw observations used for the repository report.
const labels = {
  'blood-ruby': 'blood-ruby', cruby: 'CRuby', mruby: 'mruby', zruby: 'ZRuby'
}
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
let metric = 'single', workload = 'startup', suite = 'all'
const median = list=>{
  const sorted = [...list].sort((a,b)=>a-b)
  return (sorted[Math.floor((sorted.length-1)/2)] + sorted[Math.floor(sorted.length/2)]) / 2
}

async function load(name) {
  const response = await fetch('/blood-ruby/results/'+name+'.json')
  if (!response.ok) throw new Error('Could not load '+name)
  return response.json()
}

async function charts() {
  const [single,batch,checks] = await Promise.all(['single','batch','bootstrap'].map(load))
  const total = Object.values(checks.suites).reduce((sum,suite)=>sum+suite.cases,0)
  const repo = 'https://github.com/Spaceghost/blood-ruby'
  const passed = checks.totals['blood-ruby'].pass
  $('run-label').textContent = single.utc.slice(0,10)+' UTC / Linux / '+single.architecture+' / '+passed+' of '+total+' selected Ruby tests passed'
  $('bootstrap-summary').textContent = 'This build passed '+passed+' of '+total+' selected CRuby bootstrap cases. The selection covers ten files and only a small part of the language.'
  function update() {
    const tests = metric==='compat', memory = metric==='rss', repeated = metric==='batch'
    const data = repeated?batch:single
    const sample = checks.suites[suite]
    const maxTests = sample?.cases ?? total
    const stats = Object.keys(labels).map(name=>{
      if (tests) return sample ? sample.passed[name] : checks.totals[name].pass
      const measurements = data.samples[workload][name]
      if (memory) return median(measurements.peak_kib)/1024
      return median(measurements.wall_ms)/data.repeat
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
      (repeated?'Median per repetition':'Median per process')+' · ms · lower is better'
    $('desc').textContent = tests ? 'Top-level assert_equal cases with literal strings. Output and exit status must match CRuby.' :
      repeated && workload==='startup' ? 'Start once and print 42 '+data.repeat+' times. This row shares startup across all repetitions.' : work[workload]
    $('program').textContent = tests ? 'View extractor ↗' : 'View '+workload+'.rb ↗'
    $('program').href = repo+'/blob/main/'+(tests?'tools/bootstrap_cases.rb':'bench/'+workload+'.rb')
    const note = tests ? 'These '+total+' bootstrap cases guided development. This selection covers ten files and excludes most library behavior. It cannot establish full Ruby compatibility.' :
      memory ? 'Median of '+data.rss_runs+' separate GNU time runs. Includes the VM, libraries, code and heap.' :
      'Median of '+data.runs+' fresh processes with '+(repeated?data.repeat+' repetitions in each, divided by '+data.repeat+'.':'one execution each.')+
      ' Includes launch, parsing, output and exit. No JIT.'
    $('method').textContent = note+(tests?'':' '+data.os+' · '+data.cpu_model+' · '+data.utc.slice(0,10)+' UTC.')
  }
  function choose(next) {
    metric = next
    tabs.forEach(btn=>btn.setAttribute('aria-pressed',btn.dataset.metric===metric))
    const tests = metric==='compat'
    select.labels[0].textContent = tests?'Suite':'Workload'
    const keys = tests?['all',...Object.keys(checks.suites)]:Object.keys(single.samples)
    select.replaceChildren(...keys.map(key=>new Option(key==='all'?'All suites':key,key)))
    select.value = tests?suite:workload
    update()
  }
  select.onchange=()=>{
    if (metric==='compat') suite = select.value
    else workload = select.value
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

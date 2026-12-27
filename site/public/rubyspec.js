// One mark per upstream file. Example counts and file-level outcomes have
// different denominators. The MSpec reporter computes matching passes.
const $ = id => document.getElementById(id)
const number = n => n.toLocaleString('en-US')
const outcomes = {clean:'#ffe6bd', issues:'#ff292a', partial:'#ac5351', empty:'#887b6e'}
const status = {load_error:'Error outside an example', signal:'Interrupted', timeout:'Timed out', runner:'Runner error'}
const labels = {clean:'Passed', issues:'Failures or errors', empty:'No results'}
const measures = [
  ['pass','Passed'], ['fail','Failed'], ['error','Errors'], ['skip','Skipped'], ['incomplete','Incomplete files']
]

function decode(row, columns) {
  const values = Object.fromEntries(columns.map((key,i)=>[key,row[i]]))
  values.incomplete = Number(values.status!=='complete')
  values.outcome = values.incomplete ? 'partial' : values.fail || values.error ? 'issues' : values.pass ? 'clean' : 'empty'
  return values
}

// Load one group of 128 files when a reader opens the example table.
// Each row aligns one occurrence of a description across the two engines.
function examplePanel(data,previousVersion) {
  const panel = $('spec-examples'), state = $('case-status'), filter = $('case-filter')
  const table = $('case-scroll'), rows = $('case-rows')
  const chunks = new Map()
  let selected, ticket = 0
  const query = new URLSearchParams(location.search)
  const requested = query.get('examples')
  if (Object.hasOwn(data.files,query.get('spec')) && [...filter.options].some(o=>o.value===requested)) {
    filter.value = requested
    panel.open = true
  }

  function fetchChunk(id) {
    if (!chunks.has(id)) {
      chunks.set(id,load('results/spec-'+id+'.json').then(chunk=>{
        if (chunk.binary_sha256!==data.binary_sha256 || chunk.utc!==data.utc ||
            chunk.spec!==data.sources.spec.commit) throw Error('Stale RubySpec examples')
        return chunk.files
      }).catch(error=>{
        chunks.delete(id)
        throw error
      }))
    }
    return chunks.get(id)
  }

  function makeRow([name,occurrence,blood,ruby],prior) {
    const tr = document.createElement('tr')
    const label = document.createElement('th')
    label.scope = 'row'
    label.textContent = name.replaceAll('\0','\\0').replaceAll('\n','\\n')+(occurrence>1?' (#'+occurrence+')':'')
    if (prior) {
      const note = document.createElement('small')
      const result = prior[0]==='incomplete' ? 'file incomplete' : prior[0]==='absent' ?
        'no result' : prior[0]+' · '+number(prior[1])
      note.textContent = 'v'+previousVersion+' · '+result
      label.append(note)
    }
    tr.append(label)
    for (const cell of [blood,ruby]) {
      const td = document.createElement('td')
      td.dataset.verdict = cell?.[0] || 'absent'
      td.textContent = cell ? cell[0]+' · '+number(cell[1]) : '—'
      tr.append(td)
    }
    return tr
  }

  async function display() {
    const id = ++ticket
    rows.replaceChildren()
    table.hidden = true
    if (!selected) return
    const file = selected, key = filter.value
    const link = new URL($('spec-link').href)
    if (panel.open) link.searchParams.set('examples',key)
    else link.searchParams.delete('examples')
    $('spec-link').href = link
    if (!panel.open) return
    state.textContent = 'Loading examples…'
    try {
      const files = await fetchChunk(file.chunk)
      if (ticket!==id) return
      const all = files[file.path]
      const shared = ([,,a,b])=>!file.blood.incomplete && !file.ruby.incomplete &&
        a?.[0]==='pass' && b?.[0]==='pass' && a[1]>0 && a[1]===b[1]
      if (all.filter(shared).length!==file.shared) throw Error('Inconsistent example data')
      const notes = new Map(file.notes.map(([index,verdict,count])=>[all[index],[verdict,count]]))
      const filtered = all.filter(row=>{
        const prior = notes.get(row)
        if (key==='new') return prior && (prior[0]!=='pass' || !prior[1])
        if (key==='checks') return prior?.[0]==='pass' && prior[1]>0
        if (key==='matched') return shared(row)
        if (key==='unmatched') return !shared(row)
        return key==='all' || row[2]?.[0]===key
      })
      rows.replaceChildren(...filtered.map(row=>makeRow(row,notes.get(row))))
      table.hidden = !filtered.length
      table.scrollTop = 0
      state.textContent = all.length ? number(filtered.length)+' of '+number(all.length)+
        (all.length===1?' example':' examples') : 'Neither engine reported examples for this file.'
    } catch {
      if (ticket===id) state.textContent = 'Examples unavailable. Reopen to retry.'
    }
  }
  panel.addEventListener('toggle',display)
  filter.addEventListener('change',display)
  return file=>{
    selected = file
    panel.hidden = !file
    display()
  }
}

function explore(data,baseline) {
  const report = document.querySelector('.spec-report')
  const buttons = document.querySelectorAll('[data-suite]')
  const filters = document.querySelectorAll('[data-outcome]')
  const search = $('spec-search')
  const canvas = $('spec-map')
  const ctx = canvas.getContext('2d')
  const pick = document.querySelector('.spec-pick')
  const versions = data.versions
  const revision = data.sources.spec.commit
  const change = $('spec-change')
  // Each entry is a count or null (file did not finish). Only compare
  // reports using the same harness, upstream revisions and ordered inventory.
  const compare = baseline && baseline.files_sha256 === data.files_sha256 &&
    baseline.matches?.length === Object.keys(data.files).length &&
    baseline.reference?.ruby === versions.ruby.ruby &&
    Object.entries(data.harness).every(([path,sha])=>baseline.harness?.[path] === sha) &&
    ['spec','mspec'].every(k=>baseline.sources?.[k]?.commit === data.sources[k].commit)
  const history = compare && baseline.changes?.utc===data.utc &&
    baseline.changes.binary_sha256===data.binary_sha256 ? baseline.changes : null
  if (history) {
    for (const [key,label] of [['new','Newly counted passes'],['checks','Changed expectations']]) {
      change.add(new Option(label,key))
      $('case-filter').add(new Option(label,key))
    }
  }
  const selectFile = examplePanel(data,baseline?.version)
  const files = Object.entries(data.files).map(([path,row],i)=>{
    const [notes,lost] = history?.files[path] || [[],0]
    const checks = notes.filter(([,result,n])=>result==='pass' && n>0).length
    return {
      path, chunk:Math.floor(i/128), shared:row.shared, previous:compare ? baseline.matches[i] : null,
      notes, lost, checks, gained:notes.length-checks,
      blood:decode(row['blood-ruby'],data.file_columns), ruby:decode(row.ruby,data.file_columns)
    }
  })
  const changes = {
    all:()=>true,
    new:f=>f.gained>0,
    checks:f=>f.checks>0,
    gain:f=>f.shared>(f.previous??0),
    loss:f=>f.shared<(f.previous??0),
    finished:f=>f.previous===null && !f.blood.incomplete,
    unfinished:f=>f.previous!==null && f.blood.incomplete
  }
  if (compare) {
    $('spec-base').href = 'https://github.com/Spaceghost/blood-ruby/blob/v'+encodeURIComponent(versions['blood-ruby'].runtime)+'/results/rubyspec-v'+encodeURIComponent(baseline.version)+'.md'
    $('spec-base').textContent = 'v'+baseline.version+' baseline ↗'
    document.querySelector('.spec-compare').hidden = false
  }
  let suite = '', outcome = 'all', visible = [], current = 0, cols = 1, rows = 1
  const blood = versions['blood-ruby']
  $('spec-blood').textContent = 'Blood Ruby '+blood.runtime
  $('spec-ruby').textContent = 'CRuby '+versions.ruby.ruby
  $('spec-revision').textContent = `${data.utc.slice(0,10)} UTC / ruby/spec ${revision.slice(0,9)} / MSpec ${blood.mspec}`

  function draw() {
    const w = canvas.clientWidth
    if (!w || !visible.length) return
    const scale = Math.min(3,window.devicePixelRatio||1)
    // Fit the complete inventory without scaling single-file results up
    // to giant blocks. Keep all points addressable by keyboard at any size.
    const size = Math.min(16,Math.max(4, Math.sqrt(w*245/visible.length)))
    cols = Math.max(1, Math.floor(w/size))
    rows = Math.ceil(visible.length/cols)
    const step = w/cols
    canvas.width = Math.round(w*scale)
    canvas.height = Math.ceil(step*rows*scale)
    ctx.scale(scale,scale)
    const inset = Math.max(.55,step*.105)
    const width = step-2*inset
    for(let i=0;i<visible.length;i++) {
      const kind = visible[i].blood.outcome
      const x = i%cols*step+inset, y = Math.floor(i/cols)*step+inset
      ctx.fillStyle = outcomes[kind]
      if(kind==='partial') {
        ctx.beginPath()
        ctx.moveTo(x,y+width)
        ctx.lineTo(x+width*.68,y)
        ctx.lineTo(x+width,y)
        ctx.lineTo(x+width*.32,y+width)
        ctx.fill()
      } else if(kind==='empty') {
        ctx.fillRect(x,y+width*.4,width,Math.max(1,width*.2))
      } else {
        ctx.fillRect(x,y,width,width)
        if(kind==='issues' && step>7) ctx.clearRect(x+width*.32,y+width*.32,width*.36,width*.36)
      }
    }
    const x = current%cols*step, y = Math.floor(current/cols)*step
    ctx.strokeStyle='#080706'
    ctx.lineWidth=4
    ctx.strokeRect(x-1,y-1,step+2,step+2)
    ctx.strokeStyle='#fff'
    ctx.lineWidth=1.5
    ctx.strokeRect(x+.5,y+.5,step-1,step-1)
    ctx.fillStyle='#fff'
    ctx.fillRect(x+step*.4,y+step*.4,step*.2,step*.2)
  }

  function choose(index) {
    if (!visible.length) return selectFile(null)
    current = Math.max(0,Math.min(index,visible.length-1))
    const {path,blood,ruby,shared,previous} = visible[current]
    const label = $('spec-file')
    label.textContent = path+'\u00a0↗'
    label.href = `https://github.com/ruby/spec/blob/${revision}/${path.split('/').map(encodeURIComponent).join('/')}`
    const url = new URL(location.pathname,location.origin)
    url.searchParams.set('spec',path)
    url.hash = 'rubyspec'
    $('spec-link').href = url
    selectFile(visible[current])
    const outcome = status[blood.status]||labels[blood.outcome]
    const counts = run => `${number(run.pass)} passed, ${number(run.fail)} failed, ${number(run.error)} errors`
    $('spec-detail').textContent = `${outcome} · Blood Ruby ${counts(blood)} · CRuby ${counts(ruby)} · ${number(shared)} matched`
    if (compare) $('spec-detail').textContent += ` · v${baseline.version} ${previous===null?'incomplete':number(previous)+' matched'}`
    $('spec-index').textContent = `${number(current+1)} / ${number(visible.length)}`
    $('spec-prev').disabled = !current
    $('spec-next').disabled = current+1===visible.length
    canvas.setAttribute('aria-valuemax',visible.length)
    canvas.setAttribute('aria-valuenow',current+1)
    canvas.setAttribute('aria-valuetext',path+' · '+outcome)
    draw()
  }

  function filter() {
    const term = search.value.trim().toLowerCase()
    const link = new URL(location.pathname,location.origin)
    link.hash = 'rubyspec'
    if (suite) link.searchParams.set('suite',suite)
    if (term) link.searchParams.set('find',term)
    if (compare && change.value!=='all') link.searchParams.set('change',change.value)
    if (outcome!=='all') link.searchParams.set('outcome',outcome)
    $('spec-view').href = link
    $('spec-view').hidden = $('spec-clear').hidden = !link.search
    const candidates = files.filter(f=>(!suite || f.path.startsWith(suite+'/')) && f.path.toLowerCase().includes(term))
    if (compare) for (const option of change.options) {
      option.dataset.title ||= option.textContent
      option.textContent = option.dataset.title+' ('+number(candidates.filter(changes[option.value]).length)+')'
    }
    const subset = compare ? candidates.filter(changes[change.value]) : candidates
    const counts = {all:subset.length,clean:0,issues:0,partial:0,empty:0}
    for (const f of subset) counts[f.blood.outcome]++
    for (const btn of buttons) btn.setAttribute('aria-pressed',String(suite===btn.dataset.suite))
    for (const btn of filters) {
      const key = btn.dataset.outcome
      btn.setAttribute('aria-pressed',String(outcome===key))
      btn.querySelector('b').textContent = number(counts[key])
    }
    visible = outcome==='all' ? subset : subset.filter(f=>f.blood.outcome===outcome)
    const matches = visible.reduce((n,f)=>n+f.shared,0)
    $('spec-matches').textContent = number(matches)
    if (compare) {
      const delta = matches-visible.reduce((n,f)=>n+(f.previous??0),0)
      const plus = delta>0 ? '+' : ''
      const finished = visible.filter(changes.finished).length
      const unfinished = visible.filter(changes.unfinished).length
      const info = $('spec-history')
      info.hidden = !history || !visible.length
      if (!info.hidden) {
        const total = key=>visible.reduce((n,f)=>n+f[key],0)
        const passes = (n,label)=>number(n)+' '+label+(n===1?' pass':' passes')
        const checks = total('checks')
        info.textContent = passes(total('gained'),'new')+' · '+passes(total('lost'),'lost')+' · '+
          number(checks)+' passing '+(checks===1?'example':'examples')+' ran a different number of checks'
      }
      $('spec-delta').textContent = visible.length ?
        plus+number(delta)+' matching passes · '+number(finished)+' newly complete · '+number(unfinished)+' newly incomplete' : ''
    }
    $('spec-count').textContent = `Across ${number(visible.length)} ${visible.length===1?'file':'files'}`
    $('spec-stats').replaceChildren(...measures.map(([name,title])=>{
      const tr = document.createElement('tr')
      const th = document.createElement('th')
      th.scope = 'row'
      th.textContent = title
      tr.append(th)
      for(const engine of ['blood','ruby']) {
        const cell = document.createElement('td')
        cell.textContent = number(visible.reduce((n,f)=>n+f[engine][name],0))
        tr.append(cell)
      }
      return tr
    }))
    pick.hidden = canvas.hidden = $('spec-link').hidden = $('spec-instructions').hidden = !visible.length
    $('spec-empty').hidden = !!visible.length
    choose(0)
  }

  function followHistory() {
    const select = $('case-filter')
    if (history && (change.value==='new' || change.value==='checks')) {
      select.value = change.value
      $('spec-examples').open = true
    } else if (select.value==='new' || select.value==='checks') {
      select.value = 'all'
    }
  }

  for (const btn of buttons) btn.addEventListener('click',()=>{
    suite = btn.dataset.suite
    change.value = outcome = 'all'
    followHistory()
    search.value = ''
    filter()
  })
  for (const btn of filters) btn.addEventListener('click',()=>{
    outcome = btn.dataset.outcome
    filter()
  })
  change.addEventListener('change',()=>{
    followHistory()
    outcome = 'all'
    filter()
  })
  search.addEventListener('input',filter)
  $('spec-clear').addEventListener('click',()=>{
    search.value = suite = ''
    change.value = outcome = 'all'
    followHistory()
    search.focus()
    filter()
  })
  $('spec-prev').addEventListener('click',()=>choose(current-1))
  $('spec-next').addEventListener('click',()=>choose(current+1))
  canvas.addEventListener('click',event=>{
    const box = canvas.getBoundingClientRect()
    const x = Math.floor((event.clientX-box.left)/box.width*cols)
    const y = Math.floor((event.clientY-box.top)/box.height*rows)
    choose(y*cols+x)
  })
  canvas.addEventListener('keydown',event=>{
    const move = {ArrowLeft:-1, ArrowRight:1, ArrowUp:-cols, ArrowDown:cols, PageUp:-5*cols, PageDown:5*cols,
      Home:-visible.length, End:visible.length}
    if(!Object.hasOwn(move,event.key)) return
    event.preventDefault()
    choose(current+move[event.key])
  })
  const query = new URLSearchParams(location.search)
  const requested = query.get('spec')
  if (requested && Object.hasOwn(data.files,requested)) {
    search.value = requested
  } else {
    for (const btn of buttons) if (btn.dataset.suite===query.get('suite')) suite = btn.dataset.suite
    for (const btn of filters) if (btn.dataset.outcome===query.get('outcome')) outcome = btn.dataset.outcome
    if (compare && [...change.options].some(o=>o.value===query.get('change'))) change.value = query.get('change')
    followHistory()
    search.value = (query.get('find')||'').slice(0,search.maxLength)
  }
  report.hidden = false
  filter()
  new ResizeObserver(draw).observe(canvas.parentElement)
}

async function load(path) {
  const response = await fetch('/blood-ruby/'+path)
  if(!response.ok) throw Error('RubySpec report unavailable')
  return response.json()
}

export const ready = Promise.all([load('results/rubyspec.json'),load('spec-base.json').catch(()=>null)])
  .then(([data,baseline])=>explore(data,baseline)).catch(()=>{
    const panel = document.querySelector('.spec-report')
    panel.textContent = 'The file explorer could not load. Open the RubySpec report below for the full results.'
    panel.hidden = false
  })

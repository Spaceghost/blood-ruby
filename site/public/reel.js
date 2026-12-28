// One player, two sources. The remote site replays checked-in measurements.
// Only the loopback server exposes an in-progress benchmark.
import {pose} from './optics.js'
import {drawCut} from './cut.js'
import {encodeFilm, supportsExport} from './webm.js'

const $=id=>document.getElementById(id)
const canvas=$('screen'), ctx=canvas.getContext('2d',{alpha:false})
const cut=document.createElement('canvas')
cut.width=cut.height=980
const renderCut=drawCut(cut)
const local=location.hostname==='127.0.0.1' && location.hash==='#live'
const reduced=matchMedia('(prefers-reduced-motion: reduce)')
const names={'blood-ruby':'blood-ruby',cruby:'CRuby',mruby:'mruby',zruby:'ZRuby'}
const titles={startup:'Startup',integers:'Integer loop',fibonacci:'Fibonacci',floats:'Mandelbrot',sieve:'Prime sieve',
  blocks:'Blocks',objects:'Object calls',hashes:'Hash keys',words:'Word count',allocations:'Arrays'}
const query=new URLSearchParams(location.search)
if(!local){
  const metric=query.get('metric')
  if(metric==='rss')$('dataset').value='rss'
  else $('dataset').value=(metric==='batch'?'batch':'single')+(query.get('clock')==='cpu'?'-cpu':'')
  if(query.get('compare')==='releases')$('comparison').value='releases'
}
let initialProgram=query.get('program')
const paper='#fff1d8',red='#ff2633',faded='#dab6a5'
const two=v=>String(v).padStart(2,'0')
const median=(arr)=>{
  if(!arr.length)return null
  const a=arr.slice().sort((x,y)=>x-y)
  return (a[Math.floor(a.length/2)]+a[Math.floor((a.length-1)/2)])/2
}
const saturate=x=>Math.min(1,Math.max(0,x))
const ease=x=>1-(1-saturate(x))**4
const span=4
let rows=[], total=0, timing, tick=0, playing=false, ready=false, previous=0, frame
let recording, exporting, displayed, snapshot, resume, generation=0
const precise = await supportsExport(canvas)
const realtime = canvas.captureStream && window.MediaRecorder && MediaRecorder.isTypeSupported('video/webm')
const grain=document.createElement('canvas')
grain.width=grain.height=240
const g=grain.getContext('2d'),img=g.createImageData(240,240)
let seed=314159
for(let i=0;i<img.data.length;i+=4){
  seed=(Math.imul(seed,1664525)+1013904223)>>>0
  img.data[i]=img.data[i+1]=img.data[i+2]=seed&1 ? 255 : 0
  img.data[i+3]=(seed>>>27)*(seed&1 ? .32 : 1.05)
}
g.putImageData(img,0,0)
const texture=ctx.createPattern(grain,'repeat')
const shade=ctx.createLinearGradient(0,0,1600,0)
shade.addColorStop(0,'#090606')
shade.addColorStop(.49,'#090606ec')
shade.addColorStop(1,'#09060690')

function label(text,x,y,size,color=paper,display=false,max=1550){
  ctx.font=`${size}px ${display?'Anton':'Plex'},monospace`
  ctx.textBaseline='alphabetic'
  ctx.fillStyle=color
  ctx.fillText(text,x,y,max)
}
function box(x,y,w,h,color){
  ctx.fillStyle=color
  ctx.fillRect(x,y,w,h)
}

function draw() {
  if(!rows.length)return
  const index=Math.min(rows.length-1,Math.floor(tick/span)), row=rows[index]
  const t=tick-index*span
  const key=row.key
  const lead=rows.length===1 ? '01' : two(index+1)
  box(0,0,1600,900,'#0a0506')
  renderCut(pose(tick))
  ctx.drawImage(cut,820,-43)
  ctx.fillStyle=shade
  ctx.fillRect(0,0,1600,900)
  for(let i=0;i<2;i++)for(let j=0;j<2;j++){
    const x=58+1484*i,y=54+792*j
    box(x-12,y,25,2,paper)
    box(x,y-12,2,26,paper)
  }
  const {memory,cpu,paired,precision,labels}=timing
  const kind=local&&timing.pending?'LIVE MEASUREMENTS':paired?'RELEASE COMPARISON':'BENCHMARK REPLAY'
  label('BLOOD-RUBY   /   '+kind,100,65,26)
  label(lead+'    /    '+two(rows.length),1300,65,26,red)
  label(titles[key].toUpperCase(),92,254+25*(1-ease(t*3)),153,paper,true,930)
  label(memory?'MEDIAN PEAK RSS  /  MiB':cpu?'CPU TIME  /  MS PER RUN':'WALL TIME  /  MS PER RUN',1094,184,26)
  label(memory?'LOWER USES LESS MEMORY':'LOWER IS FASTER',1094,225,26,red)
  const max=Math.max(.0001,...row.series.map(r=>r.value??0))
  const dy=row.series.length===4?107:126
  row.series.forEach(({engine,value,count},i)=>{
    const y=327+dy*i, hot=engine==='blood-ruby'
    const color=hot?red:paper
    const arrive=ease((t-.11*i)/.98)
    label(labels[engine],100,y+38,42,color,false,304)
    box(427,y+22,721,2,'#773031')
    if(value!==null){
      const length=721*value/max*arrive
      box(427,y+2,length,43,color)
      box(427+length,y-6,3,59,color)
      label(value.toFixed(precision),1200,y+40,52,color,false,252)
    }else label('pending',1200,y+38,37,faded)
    label(count+'/'+timing.runs,1483,y+32,18,faded,false,66)
  })
  if(paired && row.series.every(entry=>entry.value!==null)){
    const [old,now]=row.series
    const change=100*(now.value/old.value-1)
    const direction=Math.abs(change)<.05?'SAME':change<0?'LESS':'MORE'
    const measure=memory?'PEAK MEMORY':cpu?'CPU TIME':'WALL TIME'
    const title=direction==='SAME'?'CHANGE UNDER 0.05%':Math.abs(change).toFixed(1)+'% '+direction+' '+measure
    ctx.save()
    ctx.globalAlpha=ease((t-.38)*1.7)
    label(title,95,690,105,paper,true,1370)
    if(row.pairLabel){
      label(row.pairLabel,887,794,26,paper,false,609)
      const n=row.comparisons.length
      if(n<=32){
        const gap=6, pitch=609/n
        row.comparisons.forEach((sign,i)=>{
          const x=887+i*pitch
          const rise=ease((t-.47-.32*i/n)*3)
          if(sign>0){
            box(x,729,(pitch-gap)*rise,5,red)
            box(x,739,(pitch-gap)*rise,5,red)
          }else box(x,sign<0?729:735,(pitch-gap)*rise,sign<0?15:3,sign<0?paper:faded)
        })
      }
    }
    ctx.restore()
  }
  const unit=timing.repeat===1?'FRESH PROCESS':timing.repeat+' RUNS PER PROCESS'
  label(unit+'    /    '+timing.utc.slice(0,10)+' UTC',100,794,26)
  label(timing.cpu_model,100,852,21,faded,false,1125)
  label('SPACEGHO.ST',1340,852,22,paper)
  ctx.fillStyle=texture
  ctx.fillRect(0,0,1600,900)
  const edge=saturate((t-3.8)/.2)
  if(edge>0 && index<rows.length-1)box(0,0,1600*edge,900,red)
  $('scrub').value=tick
  if(!playing)$('toggle').textContent=tick>=total?'Replay':'Play'
  $('clock').textContent=two(Math.floor(tick/60))+':'+two(Math.floor(tick%60))
  // Selecting a program changes the control before draw runs. Compare
  // the actual row on screen so revisiting a program also updates the table.
  if(displayed!==row){
    $('workload').value=key
    if(!local){
      const target=new URL('./',location.href)
      target.searchParams.set('metric',memory?'rss':timing.repeat===1?'single':'batch')
      target.searchParams.set('program',key)
      if(cpu)target.searchParams.set('clock','cpu')
      target.hash='compare'
      $('explorer').href=target
      target.hash='play'
      $('run-frame').href=target
      $('run-frame').textContent='Run '+key+'.rb in the playground ↗'
      $('run-frame').hidden=false
    }
    $('pair-label').hidden=!row.pairLabel
    $('pair-label').textContent=row.pairLabel
    $('numbers').replaceChildren()
    for(const entry of row.series){
      const tr=document.createElement('tr')
      for(const text of [labels[entry.engine],entry.value?.toFixed(precision)??'pending',entry.count]){
        const cell=tr.insertCell()
        cell.textContent=text
      }
      $('numbers').append(tr)
    }
    displayed=row
  }
}

function transport(state){
  if(playing===state)return
  playing=state
  if(playing && tick>=total)tick=0
  $('toggle').textContent=playing?'Pause':tick>=total?'Replay':'Play'
  previous=performance.now()
  if(playing)frame=requestAnimationFrame(animate)
  else cancelAnimationFrame(frame)
}

function animate(now) {
  if(!playing)return
  const dt=now-previous
  if(dt>=32){
    tick=Math.min(total,tick+Math.max(0,dt)/1000)
    previous=now
    draw()
  }
  if(tick>=total){
    if(recording?.state==='recording')recording.stop()
    if(timing.pending && !recording)tick=0
    else return transport(false)
  }
  frame=requestAnimationFrame(animate)
}

function update(data) {
  const metric=$('dataset').value
  const paired=$('comparison').value==='releases'
  const memory=!local && metric==='rss', cpu=metric.endsWith('-cpu')
  const field=memory?'peak_kib':cpu?'cpu_ms':'wall_ms'
  const runs=memory?data.rss_runs:data.runs
  const scale=memory?1024:data.repeat
  const keys=Object.keys(titles).filter(k=>Object.hasOwn(data.samples,k))
  if(!keys.length || (!local && keys.length!==Object.keys(titles).length) || !Number.isInteger(runs) || runs<1 ||
     !Number.isInteger(data.repeat) || data.repeat<1)throw Error('Bad snapshot')
  const versions=paired ? {previous:data.previous.version,'blood-ruby':data.versions['blood-ruby']} : data.versions
  const labels=paired ? Object.fromEntries(Object.entries(versions).map(([engine,v])=>[engine,'v'+v.split(' ')[1]])) : names
  const next=keys.map(key=>{
    const inputs=Object.keys(labels).filter(engine=>engine==='previous'||data.samples[key][engine]).map(engine=>{
      const job=engine==='previous'?data.previous.samples[key]:data.samples[key][engine]
      const samples=job[field]
      if(!Array.isArray(samples)||samples.length>runs||samples.some(n=>!Number.isFinite(n)||n<=0))
        throw Error('Bad measurement')
      return {engine,samples}
    })
    if(!inputs.length || ((paired||!local) && inputs.length!==Object.keys(labels).length))throw Error('Missing runtimes')
    // The loopback server publishes after each process. Exclude a half-finished
    // pair from both bars, the percentage and the count until its partner lands.
    const pairs=paired?Math.min(...inputs.map(s=>s.samples.length)):0
    const series=inputs.map(({engine,samples})=>{
      const a=paired?samples.slice(0,pairs):samples
      return {engine,value:a.length?median(a)/scale:null,count:a.length}
    })
    let comparisons=[], pairLabel=''
    if(pairs){
      const [before,now]=inputs
      comparisons=now.samples.slice(0,pairs).map((v,i)=>Math.sign(v-before.samples[i]))
      const lower=comparisons.filter(n=>n<0).length
      pairLabel=labels['blood-ruby']+' LOWER IN '+lower+' OF '+pairs+(pairs===1?' PAIR':' PAIRS')
    }
    return {key,series,comparisons,pairLabel}
  })
  const all=next.flatMap(r=>r.series)
  const count=all.reduce((n,s)=>n+s.count,0), target=all.length*runs
  const unfinished=job=>job.wall_ms.length<data.runs
  const pending=count<target || (local && keys.some(key=>
    Object.values(data.samples[key]).some(unfinished) ||
    (data.previous && unfinished(data.previous.samples[key]))))
  if(!local && pending)throw Error('Incomplete run')
  if(local){
    snapshot=data
    $('dataset').disabled=false
    $('comparison').parentElement.hidden=!data.previous
    $('comparison').options[0].textContent='Selected runtimes'
  }
  timing={...data,runs,pending,paired,memory,cpu,labels,precision:memory?2:3}
  rows=next
  if(!ready){
    $('versions').replaceChildren(...Object.values(versions).map(version=>{
      const li=document.createElement('li')
      li.textContent=version
      return li
    }))
    const chosen=initialProgram||$('workload').value
    initialProgram=null
    $('workload').replaceChildren(...keys.map(k=>new Option(titles[k],k)))
    $('toggle').disabled=$('scrub').disabled=$('workload').disabled=false
    total=keys.length*span
    $('scrub').max=total
    tick=Math.max(0,keys.indexOf(chosen))*span+((resume ?? !reduced.matches) && !document.hidden ? 0 : 1.4)
  }
  $('measurement').textContent=memory?'Median peak MiB':cpu?'Median CPU ms / run':'Median wall ms / run'
  $('state').textContent=local ? (pending?'Live ':'Complete ')+count+'/'+target : 'Recorded  /  '+data.utc.slice(0,10)
  const scope=memory?'Peak resident memory from separate processes.':
    cpu?'User and system CPU time, excluding time waiting to run.':
    'Wall time includes startup, parsing, output, exit and scheduling delays.'
  const runsPerProcess=data.repeat+' run'+(data.repeat===1?'':'s')+' per process'
  const basis=runs===1?'one process':'the median of '+runs+' processes'
  $('detail').textContent=(pending?
    count+' of '+target+' samples checked. '+(paired?'Medians use completed pairs only.':'Medians update as programs finish.'):
    'Each bar shows '+basis+', with '+runsPerProcess+'. '+scope)+
    (paired?' Change from '+labels.previous+' to '+labels['blood-ruby']+'. The releases alternated which ran first. The percentage compares medians. The count compares individual pairs. Small differences may be noise.':'')
  $('machine').textContent=`${data.cpu_model} · CPU ${data.cpu} · ${data.os} · ${data.utc}`
  $('export').hidden=pending || !(precise || realtime)
  $('export').textContent=precise?'Save WebM':'Record WebM'
  $('export').title=precise?'Render all frames at 30 fps':'Record in real time at up to 30 fps'
  draw()
  if(!ready){
    transport((resume ?? !reduced.matches) && !document.hidden)
    resume=undefined
    ready=true
  }
}

async function load() {
  const turn=++generation
  if(!local){
    transport(false)
    ready=false
    $('state').textContent='Loading'
    $('toggle').disabled=$('scrub').disabled=$('workload').disabled=true
    $('export').hidden=true
    $('pair-label').hidden=true
    $('detail').textContent=$('machine').textContent=$('pair-label').textContent=''
    $('numbers').replaceChildren()
    $('versions').replaceChildren()
    ctx.clearRect(0,0,canvas.width,canvas.height)
  }
  try {
    const source=$('dataset').value.startsWith('batch')?'batch':'single'
    const url=local?'./stream.json':'./results/'+source+'.json'
    const r=await fetch(url,{cache:'no-store'})
    if(turn!==generation)return
    if(!r.ok)throw Error('Benchmark unavailable')
    if(r.status===204)$('state').textContent='Verifying programs'
    else{
      const data=await r.json()
      if(turn!==generation)return
      update(data)
      if(!timing.pending)return
    }
    if(local)setTimeout(load,650)
  }catch{
    if(turn!==generation)return
    transport(false)
    $('state').textContent=local?'Disconnected':'Data unavailable'
    $('detail').textContent=local?'Check the terminal for the run status and reload to reconnect.':'Reload to retry.'
  }
}

$('toggle').onclick=()=>transport(!playing)
$('scrub').oninput=()=>{tick=Number($('scrub').value);draw()}
$('workload').onchange=()=>{
  tick=rows.findIndex(row=>row.key===$('workload').value)*span+(playing?0:1.3)
  draw()
}
$('comparison').onchange=$('dataset').onchange=()=>{
  if(ready)resume=playing
  if(!local)return load()
  if(!snapshot)return
  transport(false)
  ready=false
  update(snapshot)
}
if(local){
  $('dataset').replaceChildren(new Option('Wall time','live'),new Option('CPU time','live-cpu'))
  $('dataset').disabled=true
  $('comparison').parentElement.hidden=true
}
$('fullscreen').hidden=!canvas.requestFullscreen
$('fullscreen').onclick=()=>canvas.requestFullscreen().catch(()=>{$('fullscreen').hidden=true})
const controls=['toggle','dataset','comparison','scrub','workload']
function download(blob,partial=false) {
  const a=document.createElement('a')
  a.href=URL.createObjectURL(blob)
  const topic=$('comparison').value+'-'+$('dataset').value
  a.download='blood-ruby-'+timing.utc.slice(0,10)+'-'+topic+'-'+timing.repeat+'x'+(partial?'-partial':'')+'.webm'
  a.click()
  setTimeout(()=>URL.revokeObjectURL(a.href),60000)
}

async function renderFilm() {
  transport(false)
  exporting=new AbortController()
  const detail=$('detail').textContent
  const playhead=tick
  for(const id of controls)$(id).disabled=true
  $('export').textContent='Stop and save'
  try {
    const movie=await encodeFilm(canvas,total,span,t=>{
      tick=t
      draw()
      if(Math.round(t*30)%6===0){
        $('detail').textContent='Rendering at 30 fps · '+Math.floor(t*100/total)+'% · Keep this tab open until the download starts.'
      }
    },exporting.signal)
    download(movie,exporting.signal.aborted)
    $('detail').textContent=detail
  } catch(error) {
    $('detail').textContent='Video export failed. '+error.message
  } finally {
    exporting=null
    for(const id of controls)$(id).disabled=false
    $('export').textContent='Save WebM'
    tick=playhead
    draw()
  }
}

$('export').onclick=()=>{
  if(exporting)return exporting.abort()
  if(precise)return renderFilm()
  if(recording){
    if(recording.state==='recording')recording.stop()
    transport(false)
    return
  }
  const chunks=[]
  let recorder,stream
  try{
    stream=canvas.captureStream(30)
    recorder=new MediaRecorder(stream,{mimeType:'video/webm',videoBitsPerSecond:6000000})
    recorder.start()
  }catch{
    stream?.getTracks().forEach(track=>track.stop())
    $('detail').textContent='This browser could not start a WebM recording.'
    return
  }
  for(const id of controls)$(id).disabled=true
  $('export').textContent='Stop recording'
  recorder.onerror=()=>{
    $('detail').textContent='Recording interrupted. Your browser may have reached its recording limit.'
    transport(false)
  }
  recorder.ondataavailable=e=>{if(e.data.size)chunks.push(e.data)}
  recorder.onstop=()=>{
    stream.getTracks().forEach(track=>track.stop())
    recording=null
    for(const id of controls)$(id).disabled=false
    $('export').textContent='Record WebM'
    if(chunks.length)download(new Blob(chunks,{type:'video/webm'}),tick<total)
  }
  transport(false)
  tick=0
  recording=recorder
  draw()
  transport(true)
}
document.addEventListener('visibilitychange',()=>{
  if(document.hidden){
    if(recording?.state==='recording')recording.stop()
    transport(false)
  }
})
await Promise.all([document.fonts.load('32px Anton'),document.fonts.load('26px Plex')])
await load()

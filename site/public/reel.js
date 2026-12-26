// One player, two sources. The remote site replays checked-in measurements.
// Only the loopback server exposes an in-progress benchmark.
import {pose} from './optics.js'
import {drawCut} from './cut.js'

const $=id=>document.getElementById(id)
const canvas=$('screen'), ctx=canvas.getContext('2d',{alpha:false})
const cut=document.createElement('canvas')
cut.width=cut.height=980
const renderCut=drawCut(cut)
const local=location.hostname==='127.0.0.1' && location.hash==='#live'
const reduced=matchMedia('(prefers-reduced-motion: reduce)')
const names={'blood-ruby':'blood-ruby',cruby:'CRuby',mruby:'mruby',zruby:'ZRuby'}
const titles={startup:'Startup',integers:'Integers',fibonacci:'Fibonacci',floats:'Floats',sieve:'Prime sieve',
  blocks:'Blocks',objects:'Objects',hashes:'Hashes',words:'Word count',allocations:'Allocations'}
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
let recording, generation=0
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
  label('BLOOD-RUBY   /   '+(local&&timing.pending?'LIVE MEASUREMENTS':'BENCHMARK REPLAY'),100,65,26)
  label(lead+'    /    '+two(rows.length),1300,65,26,red)
  label(titles[key].toUpperCase(),92,254+25*(1-ease(t*3)),153,paper,true,930)
  label('MEDIAN  /  MS PER RUN',1112,184,26)
  label('LOWER IS FASTER',1112,225,26,red)
  const max=Math.max(.0001,...row.series.map(r=>r.ms??0))
  const dy=row.series.length===4?107:126
  row.series.forEach(({engine,ms,count},i)=>{
    const y=327+dy*i, hot=engine==='blood-ruby'
    const color=hot?red:paper
    const arrive=ease((t-.11*i)/.98)
    label(names[engine],100,y+38,42,color)
    box(427,y+22,721,2,'#773031')
    if(ms!==null){
      const length=721*ms/max*arrive
      box(427,y+2,length,43,color)
      box(427+length,y-6,3,59,color)
      label(ms.toFixed(3),1200,y+40,52,color,false,252)
    }else label('pending',1200,y+38,37,faded)
    label(count+'/'+timing.runs,1483,y+32,18,faded,false,66)
  })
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
  if($('workload').value!==key || row.refresh){
    $('workload').value=key
    $('numbers').replaceChildren()
    for(const entry of row.series){
      const tr=document.createElement('tr')
      for(const text of [names[entry.engine],entry.ms?.toFixed(3)??'pending',entry.count]){
        const cell=tr.insertCell()
        cell.textContent=text
      }
      $('numbers').append(tr)
    }
    row.refresh=false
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
  const keys=Object.keys(titles).filter(k=>Object.hasOwn(data.samples,k))
  if(!keys.length || (!local && keys.length!==Object.keys(titles).length) || !Number.isInteger(data.runs) || data.runs<1 ||
     !Number.isInteger(data.repeat) || data.repeat<1)throw Error('Bad snapshot')
  const next=keys.map(key=>{
    const series=Object.keys(names).filter(engine=>data.samples[key][engine]).map(engine=>{
      const samples=data.samples[key][engine].wall_ms
      if(!Array.isArray(samples)||samples.length>data.runs||samples.some(n=>!Number.isFinite(n)||n<0))
        throw Error('Bad measurement')
      const ms=median(samples)
      return {engine,ms:ms===null?null:ms/data.repeat,count:samples.length}
    })
    if(!series.length || (!local && series.length!==Object.keys(names).length))throw Error('Missing runtimes')
    return {key,series,refresh:true}
  })
  const all=next.flatMap(r=>r.series)
  const count=all.reduce((n,s)=>n+s.count,0), target=all.length*data.runs
  const pending=count<target
  if(!local && pending)throw Error('Incomplete run')
  timing={...data,pending}
  rows=next
  if(!ready){
    $('versions').replaceChildren(...Object.values(data.versions).map(version=>{
      const li=document.createElement('li')
      li.textContent=version
      return li
    }))
    $('workload').replaceChildren(...keys.map(k=>new Option(titles[k],k)))
    $('toggle').disabled=$('scrub').disabled=$('workload').disabled=false
    total=keys.length*span
    $('scrub').max=total
    tick=reduced.matches ? 1.2 : 0
  }
  $('state').textContent=local ? (pending?'Live ':'Complete ')+count+'/'+target : 'Recorded  /  '+data.utc.slice(0,10)
  $('detail').textContent=`${count} checked timings · ${data.repeat} run${data.repeat===1?'':'s'} per process. `+
    (pending?'Medians change as samples arrive.':'Numbers include process startup, parsing, output and exit.')
  $('machine').textContent=`${data.cpu_model} · CPU ${data.cpu} · ${data.os} · ${data.utc}`
  $('export').hidden=pending || !canvas.captureStream || !window.MediaRecorder || !MediaRecorder.isTypeSupported('video/webm')
  draw()
  if(!ready)transport(!reduced.matches && !document.hidden)
  ready=true
}

async function load() {
  const turn=++generation
  if(!local){
    transport(false)
    ready=false
    $('state').textContent='Loading'
    $('toggle').disabled=$('scrub').disabled=$('workload').disabled=true
    $('export').hidden=true
    $('detail').textContent=$('machine').textContent=''
    $('numbers').replaceChildren()
    $('versions').replaceChildren()
    ctx.clearRect(0,0,canvas.width,canvas.height)
  }
  try {
    const url=local?'./stream.json':'./results/'+$('dataset').value+'.json'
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
$('dataset').onchange=load
$('dataset').parentElement.hidden=local
$('fullscreen').hidden=!canvas.requestFullscreen
$('fullscreen').onclick=()=>canvas.requestFullscreen().catch(()=>{$('fullscreen').hidden=true})
$('export').onclick=()=>{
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
  const controls=['toggle','dataset','scrub','workload']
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
    $('export').textContent='Save WebM'
    if(!chunks.length)return
    const a=document.createElement('a')
    a.href=URL.createObjectURL(new Blob(chunks,{type:'video/webm'}))
    a.download='blood-ruby-'+timing.utc.slice(0,10)+'-'+timing.repeat+'x.webm'
    a.click()
    setTimeout(()=>URL.revokeObjectURL(a.href),60000)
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

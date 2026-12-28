import { chromium } from 'playwright-core'
import { strict as assert } from 'node:assert'
import { stat } from 'node:fs/promises'

const url=new URL(process.argv[2] || 'http://127.0.0.1:38851/blood-ruby/live.html')
const local=url.hash==='#live'
const exportMode=process.env.WEBM_COMPARE||'releases'
assert(['engines','releases'].includes(exportMode))
const exportFrames=new Map()
const browser=await chromium.launch({executablePath:process.env.CHROME})
const names={'blood-ruby':'blood-ruby',cruby:'CRuby',mruby:'mruby',zruby:'ZRuby'}
const errors=[]
try {
  const page=await browser.newPage({reducedMotion:'reduce'})
  page.on('pageerror',e=>errors.push(e.message))
  page.on('response',r=>{if(r.status()>=400)errors.push([r.status(),r.url()])})
  // Capture text actually painted into the exported video.
  await page.addInitScript(()=>{
    const proto=CanvasRenderingContext2D.prototype, paint=proto.fillText
    window.film=[]
    proto.fillText=function(...args){
      if(this.canvas.id==='screen'){
        if(String(args[0]).startsWith('BLOOD-RUBY'))window.film=[]
        window.film.push(String(args[0]))
      }
      return paint.apply(this,args)
    }
  })
  await page.goto(url.href)
  await page.waitForSelector('#workload:enabled')
  assert.equal(await page.textContent('#toggle'),'Play')
  for(const width of [320,390,768,1280]){
    await page.setViewportSize({width,height:764})
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth))
    assert(await page.isVisible('#dataset'))
    if(!local)assert(await page.isVisible('#comparison'))
  }
  await page.locator('details:first-of-type summary').click()
  if(local){
    const status=await page.textContent('#state')
    console.log('At connection',status)
    await page.waitForFunction(()=>document.querySelector('#state').textContent.startsWith('Complete '),null,{timeout:180000})
    console.log('At finish',await page.textContent('#state'))
  }
  for(const file of local?['stream']:['single','batch']){
    const data=await (await page.request.get(new URL(local?'stream.json':'results/'+file+'.json',url).href)).json()
    if(file==='batch'){
      await page.selectOption('#dataset',file)
      await page.waitForFunction(()=>document.querySelector('#detail').textContent.includes('10 runs per process'))
    }
    assert.equal(await page.locator('#versions li').count(),Object.keys(data.versions).length)
    assert.equal(await page.locator('#workload option').count(),Object.keys(data.samples).length)
    for(const [key,values] of Object.entries(data.samples)){
      await page.selectOption('#workload',key)
      const labels=await page.evaluate(()=>window.film)
      const rows=await page.locator('#numbers tr').evaluateAll(rows=>rows.map(row=>Array.from(row.cells,c=>c.textContent)))
      const expected=[]
      for(const [k,name] of Object.entries(names)){
        if(!values[k])continue
        const a=values[k].wall_ms.sort((a,b)=>a-b)
        const result=((a[Math.floor(a.length/2)]+a[Math.floor((a.length-1)/2)])/2/data.repeat).toFixed(3)
        expected.push([name,result,String(data.runs)])
        assert(labels.includes(result) && labels.includes(name),[key,name,result,labels].join(' '))
      }
      assert.deepEqual(rows,expected)
    }
    if(local){
      assert.equal(await page.isVisible('#comparison'),!!data.previous)
      await page.selectOption('#dataset','live-cpu')
      if(data.previous)await page.selectOption('#comparison','releases')
      const program=Object.keys(data.samples)[0]
      await page.selectOption('#workload',program)
      const measured=await page.locator('#numbers tr td:nth-child(2)').allTextContents()
      const engines=data.previous?[data.previous.samples[program],data.samples[program]['blood-ruby']]:
        Object.keys(names).filter(k=>data.samples[program][k]).map(k=>data.samples[program][k])
      assert.deepEqual(measured,engines.map(row=>{
        const a=row.cpu_ms.sort((a,b)=>a-b)
        return ((a[Math.floor(a.length/2)]+a[Math.floor((a.length-1)/2)])/2/data.repeat).toFixed(3)
      }))
    }
    console.log('Checked canvas and table',file,data.runs,'samples',data.repeat,'runs per process')
  }
  if(!local){
    const files={}
    for (const type of ['single','batch']) {
      files[type]=await (await page.request.get(new URL('results/'+type+'.json',url).href)).json()
    }
    if(url.hostname==='127.0.0.1'){
      // Simulate both orders of arrival. One process finishes first each
      // round, but the two release bars must always use the same rounds.
      const live=await browser.newPage({reducedMotion:'reduce'})
      live.on('pageerror',e=>errors.push(e.message))
      const stream=new URL(url)
      stream.hash='live'
      const {versions,previous}=files.batch
      let prior=0, current=1
      const job=(n,cpu,wall)=>({cpu_ms:cpu.slice(0,n),wall_ms:wall.slice(0,n)})
      await live.route('**/stream.json',r=>r.fulfill({json:{
        ...files.batch,runs:3,repeat:10,
        versions:{'blood-ruby':versions['blood-ruby']},
        samples:{floats:{'blood-ruby':job(current,[20,30,40],[50,70,90])}},
        previous:{...previous,samples:{floats:job(prior,[30,30,90],[40,80,70])}}
      }}))
      await live.goto(stream.href)
      await live.waitForSelector('#workload:enabled')
      await live.selectOption('#comparison','releases')
      await live.selectOption('#dataset','live-cpu')
      const check=async (state,values,caption)=>{
        await live.waitForFunction(s=>document.querySelector('#state').textContent===s,state)
        assert.deepEqual(await live.locator('#numbers tr td:nth-child(2)').allTextContents(),values)
        assert.equal(await live.textContent('#pair-label'),caption?'v'+versions['blood-ruby'].split(' ')[1]+' LOWER IN '+caption:'')
        if(state.startsWith('Live ')){
          assert.match(await live.textContent('#detail'),/completed pairs only/)
          assert.equal(await live.isVisible('#export'),false)
        }
      }
      await check('Live 0/6',['pending','pending'],'')
      prior=2
      await check('Live 2/6',['3.000','2.000'],'1 OF 1 PAIR')
      current=3
      await check('Live 4/6',['3.000','2.500'],'1 OF 2 PAIRS')
      prior=3
      await check('Complete 6/6',['3.000','3.000'],'2 OF 3 PAIRS')
      await live.selectOption('#dataset','live')
      await check('Complete 6/6',['7.000','7.000'],'1 OF 3 PAIRS')
      await live.close()
      console.log('Verified complete pairs only on the live stream')
    }
    for (const mode of ['engines','releases']){
      await page.selectOption('#comparison',mode)
      await page.waitForSelector('#workload:enabled')
      for(const dataset of ['single','batch','single-cpu','batch-cpu','rss']){
        await page.selectOption('#dataset',dataset)
        await page.waitForSelector('#workload:enabled')
        const data=files[dataset.startsWith('batch')?'batch':'single']
        const memory=dataset==='rss', cpu=dataset.endsWith('-cpu')
        const key=memory?'peak_kib':cpu?'cpu_ms':'wall_ms'
        const digits=memory?2:3
        const scale=memory?1024:data.repeat
        const count=memory?data.rss_runs:data.runs
        const expected=mode==='releases'?{previous:'v'+data.previous.version.split(' ')[1],
          'blood-ruby':'v'+data.versions['blood-ruby'].split(' ')[1]}:names
        assert.equal(await page.locator('#versions li').count(),Object.keys(expected).length)
        assert.equal(await page.textContent('#measurement'),memory?'Median peak MiB':cpu?'Median CPU ms / run':'Median wall ms / run')
        for(const [program,engines] of Object.entries(data.samples)){
          await page.selectOption('#workload',program)
          const {frame,rows,href}=await page.evaluate(()=>({frame:window.film,href:document.querySelector('#explorer').href,
            rows:Array.from(document.querySelectorAll('#numbers tr'),row=>Array.from(row.cells,c=>c.textContent))}))
          const wanted=[], medians=[]
          for (const [engine,label] of Object.entries(expected)){
            const sample=engine==='previous'?data.previous.samples[program]:engines[engine]
            const x=[...sample[key]].sort((a,b)=>a-b)
            assert.equal(x.length,count)
            const value=(x[Math.floor(x.length/2)]+x[Math.floor((x.length-1)/2)])/2/scale
            medians.push(value)
            wanted.push([label,value.toFixed(digits),String(count)])
            assert(frame.includes(label) && frame.includes(value.toFixed(digits)))
          }
          assert.deepEqual(rows,wanted)
          if(dataset==='batch-cpu' && mode===exportMode)exportFrames.set(program,frame)
          assert(frame.includes(memory?'MEDIAN PEAK RSS  /  MiB':cpu?'CPU TIME  /  MS PER RUN':'WALL TIME  /  MS PER RUN'))
          assert.equal(new URL(href).searchParams.get('program'),program)
          const play = new URL(href)
          play.hash='play'
          assert.equal(await page.getAttribute('#run-frame','href'),play.href)
          assert((await page.textContent('#run-frame')).includes(program+'.rb'))
          if(program==='floats')assert(frame.includes('MANDELBROT'))
          if(mode==='releases'){
            const change=100*(medians[1]/medians[0]-1)
            const suffix=memory?'PEAK MEMORY':cpu?'CPU TIME':'WALL TIME'
            const text=Math.abs(change)<.05?'CHANGE UNDER 0.05%':
              Math.abs(change).toFixed(1)+'% '+(change<0?'LESS ':'MORE ')+suffix
            assert(frame.includes(text),[program,text,frame].join(' '))
            const earlier=data.previous.samples[program][key]
            const lower=engines['blood-ruby'][key].filter((v,i)=>v<earlier[i]).length
            const caption=expected['blood-ruby']+' LOWER IN '+lower+' OF '+count+' PAIRS'
            assert(frame.includes(caption),[program,caption,frame].join(' '))
            assert.equal(await page.textContent('#pair-label'),caption)
          }else assert.equal(await page.textContent('#pair-label'),'')
        }
      }
      console.log('All wall, CPU and memory frames verified for',mode)
    }
    const link=new URL(url)
    link.search='?metric=batch&clock=cpu&program=floats&compare='+exportMode
    await page.goto(link.href)
    await page.waitForSelector('#workload:enabled')
    assert.equal(await page.inputValue('#dataset'),'batch-cpu')
    assert.equal(await page.inputValue('#comparison'),exportMode)
    assert.equal(await page.inputValue('#workload'),'floats')
    assert.equal(await page.locator('#numbers tr').count(),exportMode==='releases'?2:4)
  }
  await page.locator('#scrub').evaluate(el=>{el.value=el.max;el.dispatchEvent(new Event('input'))})
  assert.equal(await page.textContent('#toggle'),'Replay')
  await page.click('#toggle')
  await page.waitForFunction(()=>document.querySelector('#clock').textContent==='00:01')
  await page.click('#toggle')
  assert.equal(await page.textContent('#toggle'),'Play')
  if(process.env.WEBM){
    assert(await page.isVisible('#export'))
    // Verify the data on each frame as it enters WebCodecs. Partial and
    // real-time recordings have no fixed number of frames.
    const precise=!local && process.env.FULL && await page.textContent('#export')==='Save WebM'
    if(precise)await page.evaluate(()=>{
      window.framesSent=[]
      const encode=VideoEncoder.prototype.encode
      VideoEncoder.prototype.encode=function(frame,opts){
        window.framesSent.push([frame.timestamp,frame.duration,opts.keyFrame,window.film])
        return encode.call(this,frame,opts)
      }
    })
    const saved=page.waitForEvent('download',{timeout:process.env.FULL?900000:120000})
    await page.click('#export')
    assert(await page.isDisabled('#toggle'))
    assert(await page.isDisabled('#comparison'))
    if(!process.env.FULL){
      await page.waitForFunction(()=>+document.querySelector('#scrub').value>=2,null,{timeout:110000})
      await page.click('#export')
    }
    const download=await saved
    await download.saveAs(process.env.WEBM)
    assert((await stat(process.env.WEBM)).size>1024)
    if(precise){
      const keys=await page.locator('#workload option').evaluateAll(nodes=>nodes.map(o=>o.value))
      const frames=await page.evaluate(()=>window.framesSent)
      assert.equal(frames.length,keys.length*120)
      const stamp=i=>Math.round(i*1e6/30)
      for(const [i,row] of frames.entries()){
        const key=keys[Math.floor(i/120)]
        assert.deepEqual(row,[stamp(i),stamp(i+1)-stamp(i),i%120===0,exportFrames.get(key)],'Frame '+i+' of '+key)
      }
      console.log('Checked',frames.length,'encoded frames for',exportMode)
    }
    console.log('Recorded',download.suggestedFilename())
    await page.waitForSelector('#toggle:enabled')
    if(!process.env.FULL)assert(download.suggestedFilename().endsWith('-partial.webm'))
    else assert(!download.suggestedFilename().endsWith('-partial.webm'))
  }
  assert.deepEqual(errors,[])
} finally {
  await browser.close()
}

import { chromium } from 'playwright-core'
import { strict as assert } from 'node:assert'
import { stat } from 'node:fs/promises'

const url=new URL(process.argv[2] || 'http://127.0.0.1:38851/blood-ruby/live.html')
const local=url.hash==='#live'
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
    assert.equal(await page.isHidden('#dataset'),local)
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
    console.log('Checked canvas and table',file,data.runs,'samples',data.repeat,'runs per process')
  }
  await page.locator('#scrub').evaluate(el=>{el.value=el.max;el.dispatchEvent(new Event('input'))})
  assert.equal(await page.textContent('#toggle'),'Replay')
  await page.click('#toggle')
  await page.waitForFunction(()=>document.querySelector('#clock').textContent==='00:01')
  await page.click('#toggle')
  assert.equal(await page.textContent('#toggle'),'Play')
  if(process.env.WEBM){
    assert(await page.isVisible('#export'))
    const saved=page.waitForEvent('download',{timeout:75000})
    await page.click('#export')
    assert(await page.isDisabled('#toggle'))
    if(!process.env.FULL){
      await page.waitForFunction(()=>document.querySelector('#clock').textContent==='00:02')
      await page.click('#export')
    }
    const download=await saved
    await download.saveAs(process.env.WEBM)
    assert((await stat(process.env.WEBM)).size>1024)
    console.log('Recorded',download.suggestedFilename())
    await page.waitForSelector('#toggle:enabled')
  }
  assert.deepEqual(errors,[])
} finally {
  await browser.close()
}

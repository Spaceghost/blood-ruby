import { chromium } from 'playwright-core'
import { strict as assert } from 'node:assert'

const base=process.argv[2]||'http://127.0.0.1:38851/blood-ruby/'
const browser=await chromium.launch({executablePath:process.env.CHROME,args:['--enable-unsafe-swiftshader']})
try{
  const page=await browser.newPage({viewport:{width:1360,height:820},reducedMotion:'reduce'})
  page.setDefaultTimeout(45000)
  const errors=[], videos=[]
  page.on('pageerror',e=>errors.push(e.message))
  page.on('response',r=>{
    if(r.status()>=400)errors.push([r.status(),r.url()])
    if(r.url().endsWith('.mp4'))videos.push(r.status())
  })
  if(process.env.SLOW_DATA){
    await page.route('**/results/redmine.json',async route=>{
      await new Promise(done=>setTimeout(done,1250))
      await route.continue()
    })
  }
  await page.goto(base+'#film')
  const video=page.locator('#announcement')
  await video.waitFor()
  await page.waitForSelector('.rail-metrics:not([hidden])')
  await page.waitForSelector('.plot:not([hidden])')
  await page.waitForFunction(()=>Math.abs(document.querySelector('#film').getBoundingClientRect().top-24)<2)
  assert.equal(await video.getAttribute('preload'),'none')
  assert.equal(await video.evaluate(v=>v.paused && !v.autoplay && v.controls && v.playsInline),true)
  assert.equal(videos.length,0,'No unsolicited film transfer')
  for(const width of [320,414,800,1340]){
    await page.setViewportSize({width,height:820})
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth))
  }
  const supported=await video.evaluate(v=>v.canPlayType('video/mp4; codecs="avc1.64002A, mp4a.40.2"'))
  assert(supported,'Use a browser with H.264/AAC support to check playback')
  for(const at of [20,8,4,12,24,0]){
    await page.click(`.chapters [data-time="${at}"]`)
    await page.waitForFunction(t=>{
      const v=document.getElementById('announcement')
      return v.readyState>=2 && !v.paused && !v.seeking && v.currentTime>=t && v.currentTime<t+4
        && document.querySelector('.chapters [aria-current]')?.dataset.time===String(t)
    },at)
    await video.evaluate(v=>v.pause())
  }
  const data=await video.evaluate(v=>{
    v.textTracks[0].mode='showing'
    return [v.videoWidth,v.videoHeight,v.duration]
  })
  assert.deepEqual(data,[1920,1080,32])
  await page.waitForFunction(()=>document.getElementById('announcement').textTracks[0].cues?.length===9)
  assert.deepEqual(await video.evaluate(v=>{
    const cues=Array.from(v.textTracks[0].cues)
    return [cues[0].startTime,cues.at(-1).endTime,cues.every((c,i)=>!i||cues[i-1].endTime===c.startTime)]
  }),[0,32,true])
  if(new URL(base).hostname==='spacegho.st'){
    for (const [cut,size] of [['0.10.0',21805383],['0.10.0-portrait',10401005],['0.2.0',22705488]]) {
      const src=new URL('files/blood-ruby-'+cut+'.mp4',base.replace(/\/?$/,'/')).href
      const range=await page.request.get(src,{headers:{Range:'bytes=51672-53671'}})
      assert.equal(range.status(),206)
      assert.equal(range.headers()['content-range'],'bytes 51672-53671/'+size)
      assert.equal((await range.body()).length,2000)
    }
  }
  assert.deepEqual(errors,[])
  assert(videos.length)
  console.log('Verified six chapter seeks, 9 cues and 32 seconds of 1080p video',base,videos)
} finally {
  await browser.close()
}

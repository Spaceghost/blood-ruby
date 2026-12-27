// The social card is an independently addressable snapshot. X and other
// crawlers do not send the #activesupport fragment with their requests.
import {chromium} from 'playwright-core'
import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import {createHash} from 'node:crypto'
const origin=process.argv[2]||'http://127.0.0.1:38851'
const canonical='https://spacegho.st/blood-ruby/activesupport'
const poster='https://spacegho.st/blood-ruby/files/blood-ruby-activesupport-0.11.0.jpg'
const manifest=await readFile(new URL('assay.sha256',import.meta.url),'utf8')
for(const stem of ['blood-ruby','blood.rb']){
  for(const [agent,key] of [['Twitterbot/1.0','twitter:image'],['facebookexternalhit/1.1','og:image']]){
    const headers={'User-Agent':agent}
    const doc=await fetch(origin+'/'+stem+'/activesupport?ref=social',{headers})
    assert.equal(doc.status,200)
    assert.match(doc.headers.get('Content-Type'),/^text\/html/)
    const html=await doc.text()
    const meta=new Map([...html.matchAll(/<meta (?:property|name)="(.*?)" content="(.*?)">/g)].map(([,k,v])=>[k,v]))
    assert.equal(meta.get('og:url'),canonical)
    assert.equal(meta.get('twitter:card'),'summary_large_image')
    assert.equal(meta.get(key),poster)
    assert.match(meta.get(key+':alt'),/11\.76×/)
    const res=await fetch(origin+new URL(meta.get(key)).pathname,{headers})
    assert.equal(res.headers.get('content-type'),'image/jpeg')
    const digest=createHash('sha256').update(Buffer.from(await res.arrayBuffer())).digest('hex')
    assert(manifest.includes(digest+'  '+poster.split('/').at(-1)))
  }
}
const browser=await chromium.launch({executablePath:process.env.CHROME})
try{
  const page=await browser.newPage({permissions:['clipboard-read','clipboard-write']})
  const errors=[],videos=[]
  page.on('pageerror',e=>errors.push(e.message))
  page.on('response',r=>{
    if(r.status()>=400)errors.push([r.status(),r.url()])
    if(r.url().endsWith('.mp4'))videos.push(r.status())
  })
  await page.goto(origin+'/blood-ruby/activesupport')
  await page.evaluate(()=>document.fonts.ready)
  const video=page.locator('video')
  assert(await video.evaluate(v=>v.preload==='none' && v.paused && !v.autoplay && !v.controls && v.playsInline))
  assert.equal(await video.getAttribute('poster'),new URL(poster).pathname)
  assert.equal(videos.length,0)
  for(const width of [320,390,700,800,1280,1500]){
    await page.setViewportSize({width,height:870})
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'overflow at '+width)
    assert(await page.locator('td,th').evaluateAll(cells=>cells.every(td=>td.scrollWidth<=td.clientWidth+1)))
    if(process.env.ASSAY_SHOTS && (width===390||width===1280))
      await page.screenshot({path:process.env.ASSAY_SHOTS+'/share-'+width+'.png',fullPage:true})
  }
  await page.click('#copy-cut')
  await page.waitForFunction(()=>document.getElementById('copy-cut').textContent==='Copied')
  assert.equal(await page.evaluate(()=>navigator.clipboard.readText()),canonical)
  const files=await page.locator('.downloads [download]').evaluateAll(nodes=>nodes.map(n=>n.href))
  assert.equal(files.length,4)
  for(const link of files)assert(manifest.includes('  '+link.split('/').at(-1)))
  await video.evaluate(v=>{
    v.textTracks[0].mode='showing'
    v.muted=true
  })
  await page.click('#play-cut')
  await page.waitForFunction(()=>{
    const v=document.querySelector('video')
    return v.currentTime>0 && !v.paused && v.controls && v.readyState>=2
  })
  await video.evaluate(v=>v.pause())
  assert.deepEqual(await video.evaluate(v=>[v.videoWidth,v.videoHeight,v.duration]),[1920,1080,16])
  await page.waitForFunction(()=>document.querySelector('video').textTracks[0].cues?.length===4)
  for(const at of [9,1,13,5]){
    await video.evaluate((v,t)=>{v.currentTime=t},at)
    await page.waitForFunction(t=>{
      const v=document.querySelector('video')
      return !v.seeking && v.readyState>=2 && Math.abs(v.currentTime-t)<.08 &&
        v.textTracks[0].activeCues?.[0]?.startTime===t-1
    },at)
  }
  assert(videos.includes(206))
  const sample=await page.request.get(files.find(f=>f.endsWith('.mp4')),{headers:{Range:'bytes=1012-1234'}})
  assert.equal(sample.status(),206)
  assert.equal(sample.headers()['content-range'],'bytes 1012-1234/22328106')
  assert.equal((await sample.body()).length,223)
  assert.deepEqual(errors,[])
  console.log('Checked ActiveSupport social images on both paths, six layouts, copy link, captions, 4 seeks and video ranges.')
} finally {
  await browser.close()
}

// Round-trip the same frame writer used by Save WebM. Seek across two
// clusters, then back to the beginning, without relying on a wall clock.
import { strict as assert } from 'node:assert'
import { chromium } from 'playwright-core'
import { writeFile } from 'node:fs/promises'

const url = new URL(process.argv[2] || 'http://127.0.0.1:38851/blood-ruby/live.html')
const browser = await chromium.launch({executablePath:process.env.CHROME})
try {
  const app = await browser.newPage({reducedMotion:'reduce'})
  await app.goto(url.href)
  const result = await app.evaluate(async ()=>{
    const {encodeFilm,supportsExport} = await import('./webm.js')
    const canvas = document.createElement('canvas')
    canvas.width = 160
    canvas.height = 90
    if (!await supportsExport(canvas)) throw Error('VP8 unavailable')
    const ctx = canvas.getContext('2d')
    const times = []
    const movie = await encodeFilm(canvas,3,1,t=>{
      times.push(t)
      ctx.fillStyle = ['#ff0000','#00ff00','#0000ff'][Math.floor(t)]
      ctx.fillRect(0,0,canvas.width,canvas.height)
    },new AbortController().signal)
    return {times,bytes:[...new Uint8Array(await movie.arrayBuffer())]}
  })
  assert.deepEqual(result.times,Array.from({length:90},(_,i)=>i/30))
  if(process.env.SAMPLE_WEBM)await writeFile(process.env.SAMPLE_WEBM,Buffer.from(result.bytes))
  // Decode outside the site. Its CSP deliberately permits only hosted films.
  const viewer = await browser.newPage()
  const decoded = await viewer.evaluate(async bytes=>{
    const video = document.createElement('video')
    const wait = event=>new Promise((resolve,reject)=>{
      video.addEventListener(event,()=>resolve(),{once:true})
      video.onerror = ()=>reject(Error(video.error.message))
    })
    document.body.append(video)
    const loaded = wait('loadeddata')
    video.src = URL.createObjectURL(new Blob([new Uint8Array(bytes)],{type:'video/webm'}))
    await loaded
    const canvas = document.createElement('canvas')
    const ctx = canvas.getContext('2d',{willReadFrequently:true})
    const colors = []
    for (const t of [2.3,.4,1.6,2,.03]){
      // A seek can finish before the compositor presents the new frame.
      const shown = new Promise((resolve,reject)=>{
        const timeout = setTimeout(()=>reject(Error('Frame missing at '+t)),10000)
        video.requestVideoFrameCallback(function frame(now,meta){
          if(Math.abs(meta.mediaTime-t)>.04)return video.requestVideoFrameCallback(frame)
          clearTimeout(timeout)
          resolve()
        })
      })
      const done = wait('seeked')
      video.currentTime = t
      await Promise.all([done,shown])
      ctx.drawImage(video,0,0)
      colors.push([...ctx.getImageData(20,20,1,1).data.slice(0,3)].map(n=>n>200?1:0))
    }
    URL.revokeObjectURL(video.src)
    return {duration:video.duration,width:video.videoWidth,height:video.videoHeight,colors}
  },result.bytes)
  assert.deepEqual(decoded,{duration:3,width:160,height:90,colors:[
    [0,0,1],[1,0,0],[0,1,0],[0,0,1],[1,0,0]
  ]})
  console.log('Decoded WebM, 90 frames at 30 fps, three keyframes, five seeks')
} finally {
  await browser.close()
}

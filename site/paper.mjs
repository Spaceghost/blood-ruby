// A tile of unprinted fibres, dots and small voids. Use this as an alpha
// mask on large type so the actual HTML stays selectable and scales cleanly.
import { crc32, deflateSync } from 'node:zlib'
import { chromium } from 'playwright-core'
import { writeFile } from 'node:fs/promises'

const browser = await chromium.launch({executablePath:process.env.CHROME})
try {
  const page = await browser.newPage()
  const pixels = await page.evaluate(()=>{
    let seed=1897
    const rng = ()=>((seed=(Math.imul(1664525,seed)+1013904223)>>>0)/4294967296)
    const c=document.createElement('canvas')
    const w=c.width=c.height=512
    const ctx=c.getContext('2d')
    const img=ctx.createImageData(w,w)
    for(let i=3;i<img.data.length;i+=4){
      img.data[i]=255-Math.round(Math.pow(rng(),4)*11)*4
    }
    ctx.putImageData(img,0,0)
    ctx.globalCompositeOperation='destination-out'
    for(let i=0;i<2180;i++){
      const x=rng()*w, y=rng()*w, theta=rng()*Math.PI*2
      const r=.19+Math.pow(rng(),6)*2.05
      ctx.fillStyle='rgba(0,0,0,'+(.035+rng()**3*.81)+')'
      ctx.beginPath()
      ctx.ellipse(x,y,r*1.4,r*.76,theta,0,Math.PI*2)
      ctx.fill()
      if(r<1.5) continue
      for (let j=0;j<7;j++){
        ctx.fillRect(x+3*r*(rng()-.5),y+3*r*(rng()-.5),rng()*2, rng()*1.8)
      }
    }
    for(let i=0;i<500;i++) {
      const x=rng()*w,y=rng()*w, a=rng()*10
      ctx.lineWidth=rng()*1.4
      ctx.strokeStyle='rgba(0,0,0,'+(.07+rng()**3*.31)+')'
      ctx.beginPath()
      ctx.moveTo(x,y)
      ctx.quadraticCurveTo(x+3*Math.cos(a),y+3*Math.sin(a),x+10*Math.cos(a+.4),y+10*Math.sin(a+.4))
      ctx.stroke()
    }
    // Quantize alpha for a compact single-channel texture.
    const bytes = ctx.getImageData(0,0,w,w).data
    let rows = ''
    for(let y=0;y<w;y++) {
      rows += '\0'
      for(let x=0;x<w;x++){
        const a = bytes[(y*w+x)*4+3]
        rows += String.fromCharCode(Math.round(a/8))
      }
    }
    return btoa(rows)
  })
  const u32 = n=>{ const b=Buffer.alloc(4); b.writeUInt32BE(n); return b }
  const chunk = (tag,body)=>{
    const data=Buffer.concat([Buffer.from(tag),body])
    return Buffer.concat([u32(body.length),data,u32(crc32(data))])
  }
  const png=Buffer.concat([
    Buffer.from('89504e470d0a1a0a','hex'),
    chunk('IHDR',Buffer.concat([u32(512),u32(512),Buffer.from([8,3,0,0,0])])),
    chunk('PLTE',Buffer.alloc(33*3,255)),
    chunk('tRNS',Buffer.from(Array.from({length:33},(_,i)=>Math.min(i*8,255)))),
    chunk('IDAT',deflateSync(Buffer.from(pixels,'base64'),{level:9})),
    chunk('IEND',Buffer.alloc(0))
  ])
  await writeFile(new URL('public/press.png',import.meta.url),png)
} finally {
  await browser.close()
}

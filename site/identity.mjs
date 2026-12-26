// Render the site identity from the same optics, type and mark as the page.
import { chromium } from 'playwright-core'
import { readFile, writeFile, mkdir } from 'node:fs/promises'

const root = new URL('public/',import.meta.url)
const asset = name=>new URL(name,root)
const base64 = async name=>(await readFile(asset(name))).toString('base64')

function ico(images) {
  const header = Buffer.alloc(6+16*images.length)
  header.writeUInt16LE(1,2)
  header.writeUInt16LE(images.length,4)
  let offset = header.length
  const parts = [header]
  images.forEach(({n,bytes},i)=>{
    const at = 6+i*16
    header[at] = header[at+1] = n
    header.writeUInt16LE(1,at+4)
    header.writeUInt16LE(32,at+6)
    header.writeUInt32LE(bytes.length,at+8)
    header.writeUInt32LE(offset,at+12)
    offset += bytes.length
    parts.push(bytes)
  })
  return Buffer.concat(parts)
}

async function setup(page) {
  const sizes = [16,32,48,96,180,192,512]
  const icons = await page.evaluate(async({small,large,sizes,display,mono})=>{
    const image = async src=>{
      const i = new Image()
      i.src = 'data:image/svg+xml;base64,'+src
      await i.decode()
      return i
    }
    const face = async (name,file)=>{
      const f = new FontFace(name,'url(data:font/ttf;base64,'+file+')')
      document.fonts.add(await f.load())
    }
    const [tab,gem] = await Promise.all([image(small),image(large),face('Headline',display),face('Mono',mono)])
    const icons = []
    for (const n of sizes) {
      const c = document.createElement('canvas')
      c.width = c.height = n
      const ctx = c.getContext('2d')
      const r = n>=180 ? (n===512 ? .136 : .109) : 0
      if (r) {
        const field = ctx.createRadialGradient(n/2,n*.57,0,n/2,n*.57,n*.6)
        field.addColorStop(0,'#681120')
        field.addColorStop(.75,'#160c10')
        field.addColorStop(1,'#0b0a0a')
        ctx.fillStyle = field
        ctx.fillRect(0,0,n,n)
      }
      ctx.drawImage(n<=32 ? tab : gem,n*r,n*r,n*(1-2*r),n*(1-2*r))
      icons.push(c.toDataURL().split(',')[1])
    }
    return icons
  },{sizes,small:await base64('favicon.svg'),large:await base64('mark.svg'),
     display:await base64('fonts/Anton-Regular.ttf'),mono:await base64('fonts/IBMPlexMono-Medium.ttf')})
  await mkdir(asset('icons/'),{recursive:true})
  const images = sizes.map((n,i)=>({n,bytes:Buffer.from(icons[i],'base64')}))
  for (const {n,bytes} of images) {
    if (n===48) continue
    await writeFile(asset(n===180?'apple-touch-icon.png':'icons/ruby-'+n+'.png'),bytes)
  }
  await writeFile(asset('favicon.ico'),ico(images.slice(0,3)))
}

// The artwork stays inside a 1200 × 600 safe area. Open Graph gains
// another 15 points above and below without scaling the type.
function poster({height,scale}) {
  const out = document.createElement('canvas')
  out.width = scale*1200
  out.height = scale*height
  const ctx = out.getContext('2d')
  const crystal = document.getElementById('crystal')
  const white = '#fff7e9', red = '#f52644'
  ctx.scale(scale,scale)
  ctx.translate(0,(height-600)/2)
  const line = (x,y,x2,y2,ink,width=1)=>{
    ctx.beginPath()
    ctx.moveTo(x,y)
    ctx.lineTo(x2,y2)
    ctx.lineWidth = width
    ctx.strokeStyle = ink
    ctx.stroke()
  }
  const glow = (x,y,r,a,b,stretch=1)=>{
    ctx.save()
    ctx.translate(x,y)
    ctx.scale(1,stretch)
    const g = ctx.createRadialGradient(0,0,0,0,0,r)
    g.addColorStop(0,a)
    g.addColorStop(1,b)
    ctx.fillStyle = g
    ctx.fillRect(-r,-r,r*2,r*2)
    ctx.restore()
  }
  let seed = 942
  const rand = ()=>{seed=(seed*1664525+1013904223)>>>0;return seed/4294967296}
  ctx.fillStyle = '#090808'
  ctx.fillRect(0,-32,1200,664)
  glow(889,306,550,'#780018','#1f000000')
  glow(869,340,350,'#af031a','#7e021b00')
  // Guilloche engraving on a tilted elliptical orbit.
  ctx.save()
  ctx.translate(884,293)
  ctx.rotate(.31)
  for(let i=0; i<47; i++){
    const k = i/46
    ctx.strokeStyle = 'rgba(245,46,67,'+(.32-.24*k)+')'
    ctx.lineWidth = .8
    ctx.beginPath()
    for(let j=0;j<=520;j++){
      const a = j*Math.PI/260
      const r = 275+136*k+16*Math.sin(a*7+k*6)+15*Math.sin(a*3-k*3)
      const x = Math.cos(a)*r
      const y = Math.sin(a)*(r*.76+15*Math.sin(a*4+k*3))
      if(j===0) ctx.moveTo(x,y)
      else ctx.lineTo(x,y)
    }
    ctx.closePath()
    ctx.stroke()
  }
  ctx.restore()
  for(let i=0;i<2900;i++){
    const x=rand()*1200,y=rand()*660-30
    if (x<570 || rand()<.45) continue
    ctx.fillStyle = 'rgba(253,75,81,'+rand()*.55+')'
    ctx.fillRect(x,y,rand()*2+.1,rand()*2+.1)
  }
  const shift = ctx.createLinearGradient(440,0,670,0)
  shift.addColorStop(0,'#090808')
  shift.addColorStop(1,'#09080800')
  ctx.fillStyle = shift
  ctx.fillRect(0,-32,670,664)
  // A soft contact shadow and a reflected pool sit below the pavilion.
  glow(867,551,243,'#030003','#08020200',.12)
  glow(862,553,196,'#ec0324a6','#ce0b2b00',.042)
  ctx.drawImage(crystal,492,-70,760,760)
  const sparkle=(x,y,r)=>{
    ctx.save()
    ctx.globalCompositeOperation='screen'
    ctx.translate(x,y)
    ctx.rotate(.12)
    glow(0,0,r,'#ff574cbd','#ff332600')
    glow(0,0,r*.33,'#ffffca','#ffb19b00')
    for(let i=0;i<4;i++){
      ctx.beginPath()
      ctx.moveTo(-.6,0)
      ctx.lineTo(0,-r*(i%2===1?1.12:.72))
      ctx.lineTo(2,0)
      ctx.fillStyle = '#fff6e6'
      ctx.fill()
      ctx.rotate(Math.PI/2)
    }
    ctx.restore()
  }
  sparkle(631,219,57)
  const type=(s,x,y,w,h,color)=>{
    ctx.fillStyle = color
    ctx.font = '230px Headline'
    ctx.letterSpacing = '-4px'
    const m = ctx.measureText(s)
    ctx.save()
    ctx.translate(x,y)
    ctx.scale(w/(m.actualBoundingBoxRight+m.actualBoundingBoxLeft),h/(m.actualBoundingBoxAscent+m.actualBoundingBoxDescent))
    ctx.fillText(s,m.actualBoundingBoxLeft,m.actualBoundingBoxAscent)
    ctx.restore()
  }
  type('BLOOD',64,65,482,188,white)
  type('-RUBY',64,267,482,188,red)
  ctx.letterSpacing = '-.7px'
  ctx.fillStyle = white
  ctx.font = '24px Mono'
  ctx.fillText('A Ruby interpreter written in Blood.',65,523,490)
  for (const [x,y] of [[29,29],[1171,29],[29,571],[1171,571]]) {
    line(x-6,y,x+6,y,'#ab777a')
    line(x,y-6,x,y+6,'#ab777a')
  }
  // Generate the print texture in the same pass as the artwork.
  const field=ctx.createImageData(out.width,out.height)
  for(let i=0;i<field.data.length;i+=4){
    const v=rand(), value=v>.5?255:0
    field.data[i]=field.data[i+1]=field.data[i+2]=value
    field.data[i+3]=Math.round(Math.abs(v-.5)*22)
  }
  const noise = document.createElement('canvas')
  noise.width=out.width
  noise.height=out.height
  noise.getContext('2d').putImageData(field,0,0)
  ctx.resetTransform()
  ctx.drawImage(noise,0,0)
  return out.toDataURL('image/jpeg',.95).split(',')[1]
}

const browser = await chromium.launch({executablePath:process.env.CHROME,args:['--enable-unsafe-swiftshader']})
try {
  const page = await browser.newPage({viewport:{width:1280,height:1280},reducedMotion:'reduce'})
  page.on('pageerror',e=>console.error(e.message))
  await page.setContent('<figure class="specimen"><canvas id="crystal" style="width:1240px;height:1240px" data-limit="1240" data-angle="0.04" data-tilt="0.37" data-lean="-0.38"></canvas><button class="motion"></button></figure>')
  const optics = await readFile(asset('optics.js'),'utf8')
  const viewer = await readFile(asset('gem.js'),'utf8')
  await page.addScriptTag({content:optics+'\n'+viewer.replace(/^import .*\n/,''),type:'module'})
  await page.waitForSelector('#crystal.ready')
  await setup(page)
  // Alternate digital studies stay separate from the public print cards.
  const studies = new URL('../film/out/studies/', import.meta.url)
  await mkdir(studies,{recursive:true})
  for (const [name,height] of [['twitter',600],['opengraph',630]]) {
    const b64 = await page.evaluate(poster,{height,scale:1.5})
    const bytes = Buffer.from(b64,'base64')
    await writeFile(new URL(name+'.jpg',studies),bytes)
    console.log(name,1800,'×',height*1.5,bytes.length,'bytes')
  }
} finally {
  await browser.close()
}

// A canvas renderer for browsers without WebGL2. Intersect the very same
// cutting planes as the ray tracer so rotation and perspective stay intact.
import {cycleSeconds,facets,rotation} from './optics.js'

const dot = (a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
const cross = (a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
const move = (a,b,s)=>a.map((x,k)=>x+b[k]*s)
const clamp = v=>Math.max(0,Math.min(1,v))
const unit = a=>a.map(v=>v/Math.hypot(...a))
const tau = 2*Math.PI
function stone() {
  const planes = []
  for(let i=0;i<facets.length;i+=4) planes.push({n:[...facets.slice(i,i+3)],d:facets[i+3]})
  return planes.map(({n,d},id)=>{
    const u=unit(cross(n,Math.abs(n[1])>.9?[0,0,1]:[0,1,0])), v=cross(n,u)
    const center=n.map(x=>x*d)
    let verts = [[2,2],[-2,2],[-2,-2],[2,-2]].map(([x,y])=>move(move(center,u,x),v,y))
    for(const plane of planes){
      if(plane.n===n) continue
      const next=[]
      verts.forEach((a,i)=>{
        const b=verts[(i+1)%verts.length]
        const da=dot(a,plane.n)-plane.d,db=dot(b,plane.n)-plane.d
        if(da<=0) next.push(a)
        if((da<=0)!==(db<=0)) next.push(move(a,move(b,a,-1),da/(da-db)))
      })
      verts=next
    }
    return {id,n,d,verts}
  }).filter(face=>face.verts.length>=3)
}

function drop(ctx,x,y,r,stretch,angle) {
  ctx.save()
  ctx.translate(x,y)
  ctx.rotate(angle)
  ctx.scale(r,r*stretch)
  const paint=ctx.createRadialGradient(-.28,-.48,.08,0,0,1)
  paint.addColorStop(0,'#ff8b70')
  paint.addColorStop(.16,'#ff2633')
  paint.addColorStop(.82,'#68000d')
  paint.addColorStop(1,'#ed1225')
  ctx.fillStyle=paint
  ctx.beginPath()
  ctx.arc(0,0,1,0,tau)
  ctx.fill()
  ctx.fillStyle='#fff0cd'
  ctx.beginPath()
  ctx.ellipse(-.38,-.59,.23,.086,-.52,0,tau)
  ctx.fill()
  ctx.restore()
}

export function drawCut(canvas) {
  const ctx=canvas.getContext('2d')
  const faces=stone()
  return ({time,tilt,azimuth,lean,height,lamp,lens})=>{
    const m=rotation(tilt,azimuth,lean)
    const turn=([x,y,z])=>[0,1,2].map(k=>m[k]*x+m[k+3]*y+m[k+6]*z)
    const project=([x,y,z])=>[x/(1-z/4.85),-(y+height)/(1-z/4.85)]
    const scale=canvas.width/(2*lens[0])
    ctx.setTransform(scale,0,0,scale,canvas.width/2,canvas.height/2)
    ctx.clearRect(-2,-2,4,4)
    const phase=time*tau/cycleSeconds
    const beads=front=>{
      for(let i=0;i<96;i++){
        const a=i*2.4-2*phase
        const r=1.08+.083*Math.sin(i*93+10*phase)
        const p=turn([r*Math.cos(a),.16*Math.cos(i*551+5*phase),r*Math.sin(a)])
        if((p[2]>0)!==front) continue
        const [x,y]=project(p)
        drop(ctx,x,y,.005+.038*Math.pow(.5+.5*Math.sin(i*3282),5),1.2+.9*Math.cos(i)**2,lean-a)
      }
    }
    beads(false)
    const tip=project(turn([0,-1.039,0]))
    for(let i=0;i<6;i++){
      const t=(time*28/cycleSeconds+i/6)%1
      const radius=.052*(1-t)*(.85+.15*Math.cos(i))*clamp(t*7)
      if (radius<.0001) continue
      drop(ctx,tip[0]+Math.sin(i*71)*t*.25,tip[1]+1.82*t*t,radius,1+2*t,.11*Math.sin(i))
    }
    const light=unit([-.47+lamp,.84,.58])
    for(const front of [false,true]){
      for(const {n,d,verts,id} of faces) {
        const normal=turn(n)
        if((normal[2]*4.85-height*normal[1]>d)!==front) continue
        const v=verts.map(p=>project(turn(p)))
        const grad=ctx.createLinearGradient(...v[0],...v[2])
        const bounce=Math.cos(id*9+normal[0]*13+normal[2]*8+lamp*4)
        const glow=clamp(.29+dot(normal,light)*.42+bounce*.31)
        const flash=clamp(1-Math.abs(dot(normal,light)-.69)*42)
        grad.addColorStop(0,'rgb('+(45+210*glow)+' 0 18)')
        grad.addColorStop(.65,'rgb('+(85+170*glow)+' '+(12*glow)+' '+(8+23*glow)+')')
        grad.addColorStop(1,flash>.34?'#ffe0b9':glow>.55?'#ff2534':'#780015')
        ctx.globalAlpha=front ? .88 : 1
        ctx.fillStyle=grad
        ctx.strokeStyle=flash>.38?'#fff4da':'#ff445456'
        ctx.lineWidth=(id>56?1.1:.68)/scale
        ctx.beginPath()
        ctx.moveTo(...v[0])
        for(const p of v.slice(1))ctx.lineTo(...p)
        ctx.closePath()
        ctx.fill()
        ctx.stroke()
      }
    }
    ctx.globalAlpha=1
    beads(true)
  }
}

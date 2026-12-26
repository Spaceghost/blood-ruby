// Render deterministic RGBA frames to stdout. The editorial camera uses the
// same mesh and tracing code as the website, with a finite aperture, curved
// streams, multiple shutter samples and a print finish.
import {readFileSync,writeSync} from 'node:fs'
import {offscreen} from './egl.mjs'
import {pose,rotation,createScene} from '../site/public/optics.js'

const text=name=>readFileSync(new URL(name,import.meta.url),'utf8')
const stream=text('liquid.glsl')
function lensShader(source){
  if(!source.includes('vec3 jewel('))return source
  return source.replace('in vec2 sensor;', 'in vec2 sensor;\nuniform vec4 filmEye;')
    .replace('void main() {',stream+'\nvoid main() {')
    .replace('vec3 view = normalize(vec3(sensor,-EYE.z));',`
      vec3 cam=EYE+vec3(filmEye.xy,0.);
      vec3 view=normalize(vec3(sensor,-EYE.z)-vec3(filmEye.xy*EYE.z/(EYE.z-filmEye.z),0.));
    `)
    .replace('jewel(EYE-center','jewel(cam-center')
    .replace('vec3 o = EYE-root;', 'vec3 o = EYE+vec3(filmEye.xy,0.)-root;')
    .replace('vec3 o=current(EYE);','vec3 origin=EYE+vec3(filmEye.xy,0.);vec3 o=current(origin);')
    .replace('current(EYE+ray)','current(origin+ray)')
    .replace('vec3 p=EYE+ray*t;', 'vec3 p=origin+ray*t;')
    .replace('if (c.r<0.) {',`
      if(splash.x>.001){
        vec3 ribbon=jet(view,depth);
        if(ribbon.r>=0.) c=ribbon;
      }
      if (c.r<0.) {`)
    .replace('c+grain(gl_FragCoord.xy)','c+.27*grain(gl_FragCoord.xy)')
    .replace('float key = silk(refl,strip,.75,.137,.08);','float key = silk(refl,strip,.64,.113,.07);')
    .replace('vec3 skin =',`
      // A light grazes the upper facets as the camera passes over the table.
      float stripKey=silk(refl,vec3(-.9+light.x,.89,.06),.45,.016,.43);
      gloss+=.72*stripKey;
      vec3 skin =`)
    .replace('skin + fire*(1.-fresnel)','skin + fire*(1.-fresnel)*.86')
    .replace('c += PAPER *',`
      float grains=noise(floor(hit.xy*280.));
      float silkBand=sin(180.*(hit.x+.33*hit.y)+18.*hit.z);
      float flaw=pow(sat(silkBand),12.)*pow(grains,4.);
      c+=flaw*vec3(.094,.052,.037);
      c += PAPER *`)
}

const sat=x=>Math.min(1,Math.max(0,x))
const smooth=(x,a,b)=>{const y=sat((x-a)/(b-a));return y*y*(3-2*y)}
const ease=(x,a,b)=>1-(1-sat((x-a)/(b-a)))**4
const mix=(x,y,p)=>x+(y-x)*p
const impulse=(x,at,duration)=>Math.exp(-(((x-at)/duration)**2))

function camera(t){
  const n=Math.floor(t/4), s=t-4*n, u=s/4
  const m=pose(t)
  let x=0,y=0,lens=1.25,aperture=.01,focus=.6
  let brightness=1, flash=0, screen=.64, bloom=.58
  let roll=.43,pitch=.26,width=.91,phase=t*.63
  if(n===0){
    if(s<2){
      const turn=ease(s,0,2.7)
      m.tilt=.53+turn*.41
      m.azimuth=2.04-turn*.89
      m.lean=-.51+turn*.86
      m.lamp=mix(-1.02,.53,smooth(s,0,2.1))
      lens=.101+.36*turn
      x=mix(-.46,.065,turn)
      y=mix(.51,.38,turn)
      m.exposure=mix(.047,1,smooth(s,.14,1.87))
      brightness=smooth(s,.04,.41)
      flash=impulse(s,.50,.055)*.36
      focus=.75
      aperture=.062
      width=0
    }else{
      // The culet holds still in the finder while the pendant lengthens.
      const follow=smooth(s,3.03,3.98)
      m.time=mix(3.66,4.93,(s-2)/2)
      m.tilt=.125+.014*Math.sin(s*2)
      m.azimuth=.32+s*.25
      m.lean=.18+.13*smooth(s,2,4)
      m.lamp=.5*Math.sin(s*3)
      const rot=rotation(m.tilt,m.azimuth,m.lean),z=-1.039*rot[5],f=4.85/(4.85-z)
      x=-1.039*rot[3]*f-.02
      y=(m.height-1.039*rot[4])*f-.145-.548*follow
      lens=.329-.092*smooth(s,2,3.52)+.11*follow
      focus=z
      aperture=.03
      bloom=.34
      width=0
      flash=1.95*impulse(s,3.993,.061)
    }
  }else if(n===1 || n===9){
    const open=ease(s,0,.88)
    const strike=smooth(s,3.44,4)
    const end=n===9
    m.time=(end?7.97:3.1)+s*1.13
    m.lean=.402+.056*Math.sin(s*1.2)+(1-open)*.38
    m.tilt=.35-.205*u+.08*Math.cos(1.5*s)
    m.azimuth=.21+.17*s-(1-open)*1.51
    m.lamp=.46*Math.sin(s*1.91)
    x=-.99+.29*(1-open)-.053*u
    y=.035
    lens=1.36+.062*u-.81*(1-open)
    width=.86+.19*Math.sin(1.45*s)
    pitch=.43-.1*u
    roll=.467+.06*Math.sin(s*1.44)
    bloom=.62
    phase=.38+.72*s
    screen=1.04
    flash=1.42*impulse(s,0,.072)
    if(end){
      brightness=1-smooth(s,3.6,4)
      lens+=.047*u
    }else{
      lens-=.96*strike
      x+=1.12*strike
      m.azimuth+=1.23*strike
      flash+=1.32*impulse(s,3.99,.061)
    }
  }else if(n===2){
    brightness=0
    width=0
    lens=5
  }else if(n===5){
    // Macro orbit around the liquid sheet, then a fast rack to the stone.
    const spin=smooth(s,0,4), pan=smooth(s,1.56,2.46)
    m.time=t*.68
    m.tilt=.05+.53*spin
    m.azimuth=.066+.44*s
    m.lean=.47-.28*spin
    m.lamp=-.63+1.26*spin
    width=1.05
    pitch=.41
    roll=.39
    phase=1.057+.43*s
    lens=.295+.485*pan+.109*u
    aperture=.055
    focus=1.17-.62*pan
    bloom=.7
    x=.28-.83*spin
    y=-.61+.665*pan
    flash=.75*impulse(s,0,.059)+1.24*impulse(s,3.975,.062)
  }else{
    // High-contrast detail travels behind the typography and data.
    m.time=s+4
    m.tilt=.24+.39*u
    m.azimuth=n*1.191+.14*s
    m.lean=(n%2?.4:-.45)+.05*Math.cos(s)
    m.lamp=.47*Math.sin(1.41*s)
    m.exposure=.67
    width=.8
    pitch=.47
    x=-.96+.083*u
    y=.24+.17*Math.sin(s)
    lens=.42+.118*u
    aperture=.057
    bloom=.71
    brightness=n===8?.43:.30
    flash=.64*impulse(s,0,.051)
  }
  return {...m,lens:[lens*16/9,lens,x,y],look:[brightness,flash,screen,bloom],
    aperture,focus,splash:[width,roll,pitch,phase]}
}

const width=Number(process.env.WIDTH||1920), height=width*9/16
const samples=Number(process.env.SAMPLES||4)
const fps=Number(process.env.FPS||60)
const start=Number(process.argv[2]||0), end=Number(process.argv[3]||Math.floor(40*fps))
const select=process.env.FRAMES?.split(',').map(Number)
const frames=select || Array.from({length:end-start},(_,i)=>start+i)
const device=Number(process.env.DEVICE||0)
const ctx=offscreen(width,height,device,lensShader)
const scene=createScene(ctx)
const capture=ctx.plate(text('print.frag'))
const begin=performance.now()
for(const frame of frames){
  const count=frame>=8*fps && frame<12*fps ? 1 : samples
  for(let j=0;j<count;j++){
    const frac=(j+.5)/count
    const m=camera((frame+.465*frac)/fps)
    m.grain=frame
    const angle=2.39996323*(j+frame*.43)
    const r=Math.sqrt(frac)*m.aperture
    m.eye=[Math.sin(angle)*r,Math.cos(angle)*r,m.focus,0]
    const f=m.lens[1]*2/height
    m.lens[2]+=f*(frac-.5)
    m.lens[3]+=f*(((j*.61803399+.31)%1)-.5)
    capture(scene,m,j)
  }
  const pixels=ctx.read()
  let offset=0
  while(offset<pixels.length)offset+=writeSync(1,pixels,offset,pixels.length-offset)
  if(frame%(fps*2)===0)console.error('frame',frame,'elapsed',Math.round(performance.now()-begin),'ms')
}
ctx.close()

// Offline lens for the Blood Ruby cover and 16-second ActiveSupport loop.
// Intersect the website's actual facet mesh and solve a fresh ray path for
// every shutter sample. No poster or cutout participates in the animation.
import {readFileSync,writeSync} from 'node:fs'
import {offscreen} from '../egl.mjs'
import {pose,createScene} from '../../site/public/optics.js'

const src=name=>readFileSync(new URL(name,import.meta.url),'utf8')
const liquid=src('../liquid.glsl')
function lensShader(source) {
  if(source.includes('float lane =')) return source
    .replace('size *= .424;', 'size *= .67;')
    .replace('lane += .09;', 'lane += .13 + .104*h;')
    .replace('lift *= 2.;', 'lift *= 2.55;')
    .replace('float lift = (k-.5)*.31;', 'float lift = (k-.5)*.37;')
    .replace('float mask = .23+', 'float mask = .32+')
  if(!source.includes('vec3 jewel(')) return source
  return source.replace('in vec2 sensor;', 'in vec2 sensor;\nuniform vec4 filmEye;')
    .replace('void main() {',liquid+'\nvoid main() {')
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
      vec3 ribbon=jet(view,depth);
      if(ribbon.r>=0.) c=ribbon;
      if (c.r<0.) {`)
    .replace('c+grain(gl_FragCoord.xy)','c+.24*grain(gl_FragCoord.xy)')
    .replace('float key = silk(refl,strip,.75,.137,.08);','float key = silk(refl,strip,.64,.088,.09);')
    .replace('vec3(.455,3.73,3.16)','vec3(.658,4.18,3.67)')
    .replace('2.8*back','1.67*back')
    .replace('.12,.003,.007','.067,.002,.006')
    .replace('.24+.8*sat','.19+.64*sat')
    .replace('edge)*330.', 'edge)*560.')
    .replace('vec3(1.04,.8,.86)','vec3(1.27,.82,.87)')
    .replace('float fill = .44','float fill = .32')
    .replace('return .003 + fill',`
      // A rake of narrow strip boxes reflected through the pavilion makes
      // the crown sparkle as individual facets sweep across the key.
      vec2 at = onCard(r,vec3(.53,.28,-.88));
      float grate=step(.83,cos(at.x*46.+at.y*11.));
      float bank=grate*silk(r,vec3(.53,.28,-.88),.56,.64,.29);
      float rim = silk(r,vec3(-.83,-.28,.57),.052,.58,.3);
      return 4.*bank+4.2*rim + .002 + fill`)
    .replace('vec3 skin =',`
      float glimmer=silk(refl, vec3(-.87+light.x,.79,.03),.56,.013,.55);
      float pin=silk(refl,vec3(.49,.92,.87),.8,.017,.34);
      float shutter=silk(refl,vec3(.72,.42,-.06),.061,1.25,.12);
      gloss+=.8*glimmer+.65*pin+.86*shutter;
      vec3 skin =`)
    .replace('vec3 c = skin + fire*(1.-fresnel);',`
      vec3 c = skin + fire*(1.-fresnel)*.98;
      float fault=sin(hit.x*180.+hit.z*83.-hit.y*112.);
      c+=step(.75,fault)*pow(noise(floor(hit.xy*220.)),4.)*vec3(.098,.013,.012);`)
}

const sat=x=>Math.min(1,Math.max(0,x))
const smooth=(x,a,b)=>{const y=sat((x-a)/(b-a));return y*y*(3-2*y)}
const impulse=(x,at,duration)=>Math.exp(-(((x-at)/duration)**2))

function camera(t) {
  const s=t%4, n=Math.floor(t/4), u=s/4
  const m=pose(t+2.72)
  let aperture=.012, focus=.55, lens=1.16
  let roll=.49, pitch=.38, width=1.07, phase=t*.67
  let screen=.98,bloom=.54,brightness=1
  let flash=.57*impulse(s,3.985,.037)
  let x=-.994, y=.028
  if(n===0||n===3) {
    // Both sides of the loop meet on the same ray, light and velocity.
    const p=n===3?s-4:s
    const travel=smooth(Math.abs(p),3.55,4)
    m.time=6.55+p*.94
    m.tilt=.259+.138*Math.sin(p*.91)
    m.azimuth=.572+p*.34+Math.sign(p)*1.28*travel
    m.lean=.44+.094*Math.sin(p*.84)
    m.lamp=.47*Math.sin(p*1.66+.672)
    m.height=.169+.028*Math.cos(p*1.71)
    lens=1.238+.045*Math.sin(p*1.63)-.84*travel
    roll=.509+.055*Math.sin(p*1.49)
    pitch=.325+.074*Math.sin(p*.79)
    width=1.125+.16*Math.sin(2.*p)
    phase=3.86+p*.78
    x=-1.015+.836*travel
    y=.032-.061*Math.sin(p*.78)
    if(n===3)flash=.7*impulse(s,0,.061)
  } else if(n===1) {
    // Ride the sheet of liquid, then rack from its leading edge to the culet.
    const slide=smooth(s,.65,3.8)
    m.time=3.68+s*.83
    m.tilt=.06+.44*slide
    m.azimuth=.86+s*.55
    m.lean=.45+.12*Math.cos(s*1.3)
    m.lamp=.72*Math.sin(2.*s)
    aperture=.052
    focus=1.12-.61*slide
    width=1.17
    phase=3.2+.32*s
    lens=.362+.31*slide
    x=.046-.68*slide
    y=-.491+.64*slide
    bloom=.72
    flash+=.83*impulse(s,0,.064)
  } else {
    const out=smooth(s,3.53,4)
    m.time=8.94+s
    m.lean=-.5-.16*u
    m.azimuth=.48-.31*s
    m.tilt=.6-.53*u
    m.lamp=.63*Math.sin(2.6*s)
    x=-.777+.57*out
    y=.095+.19*Math.cos(s)
    lens=.866-.37*out
    aperture=.023
    roll=-.33
    width=1.18
    brightness=.48
    flash+=.78*impulse(s,0,.058)
  }
  return {...m,lens:[lens*16/9,lens,x,y],look:[brightness,flash,screen,bloom],
    aperture,focus,splash:[width,roll,pitch,phase]}
}

// Use the same print process as the announcement. Shape the exposure to
// the space the type occupies in this edition.
const print=src('../print.frag').replace(/    float title=[\s\S]*?    c\*=look.x;/,`
    float section=floor(sec/4.);
    float start=section==1.?.45:(section==2.?.56:.418);
    c*=.038+.962*smoothstep(start,start+.112,uv.x);
    c*=.25+.75*smoothstep(.071,.195,uv.y);
    c*=look.x;`)
const width=Number(process.env.WIDTH||1920),height=width*9/16
const samples=Number(process.env.SAMPLES||8),fps=60
const frames=process.env.FRAMES?.split(',').map(Number) || Array.from({length:960},(_,i)=>i)
const ctx=offscreen(width,height,Number(process.env.DEVICE||0),lensShader)
const scene=createScene(ctx)
const capture=ctx.plate(print)
const begin=performance.now()
for(const frame of frames){
  for(let j=0;j<samples;j++){
    const frac=(j+.5)/samples
    const m=camera((frame+.485*frac)/fps)
    m.grain=frame
    const angle=2.39996323*(j+.43*frame)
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
  if(frame%120===0)console.error('frame',frame,'elapsed',Math.round(performance.now()-begin),'ms')
}
ctx.close()

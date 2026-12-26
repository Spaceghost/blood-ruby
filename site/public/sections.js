import {ready as results} from './results.js'
import {ready as rails} from './rails.js'
import {ready as specs} from './rubyspec.js'
import {ready as components} from './components.js'

// Restoring a fragment before the charts expand leaves deep links a
// screen above the target. Only reposition on first load, before user input.
const hash=location.hash
if(['#film','#rubyspec','#rails','#activesupport','#build'].includes(hash)){
  const stop=new AbortController()
  const cancel=()=>stop.abort()
  for(const event of ['wheel','pointerdown','touchstart','keydown','hashchange'])
    addEventListener(event,cancel,{passive:true,signal:stop.signal})
  const loaded=document.readyState==='complete' ? null :
    new Promise(resolve=>addEventListener('load',resolve,{once:true}))
  await Promise.all([results,rails,components,specs,loaded,document.fonts.ready])
  if(!stop.signal.aborted && location.hash===hash)
    document.querySelector(hash).scrollIntoView({behavior:'instant'})
  stop.abort()
}

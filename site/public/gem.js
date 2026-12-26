import { createScene, pose } from './optics.js'

let canvas = document.querySelector('#crystal')
const stage = document.querySelector('.specimen')
const motion = matchMedia('(prefers-reduced-motion: reduce)')
let gl = canvas.getContext('webgl2', {
  alpha:true, depth:true, antialias:false, premultipliedAlpha:false,
  preserveDrawingBuffer:true, powerPreference:'low-power'
})

let render
if (gl) {
  try {
    render = createScene(gl)
  } catch {
    // A canvas already bound to WebGL cannot acquire a 2D context.
    const fresh = canvas.cloneNode(false)
    canvas.replaceWith(fresh)
    canvas = fresh
    gl = null
  }
}
if (!gl) render = (await import('./cut.js')).drawCut(canvas)

{
  let angle = 0, tilt = 0, drag
  let time = 0, then, frame, visible = true
  let playing = !motion.matches
  const toggle = stage.querySelector('.motion')
  function setPlaying(state) {
    playing = state
    then = undefined
    toggle.textContent = playing ? 'Ⅱ Pause' : '▷ Play'
    toggle.setAttribute('aria-label',playing ? 'Pause animation' : 'Play animation')
    redraw()
  }
  function redraw() {
    if (visible && !document.hidden && !frame) frame = requestAnimationFrame(draw)
  }
  function draw(now) {
    frame = null
    if (!visible || document.hidden || gl?.isContextLost()) return
    const dt = then == null ? 0 : now-then
    if (dt && dt<32 && !drag && playing) return redraw()
    then = now
    if (playing && !drag) time += Math.min(100,dt)*.001
    const view = pose(time)
    view.tilt += tilt
    view.azimuth += angle
    render(view)
    if (!canvas.classList.contains('ready')) canvas.classList.add('ready')
    if (playing && !drag) redraw()
  }
  function size() {
    const n = Math.min(960, Math.round(canvas.clientWidth*Math.min(devicePixelRatio,1.6)))
    if (!n) return
    canvas.width = canvas.height = n
    gl?.viewport(0,0,n,n)
    redraw()
  }
  new ResizeObserver(size).observe(canvas)
  new IntersectionObserver(([entry])=>{
    visible = entry.isIntersecting
    then = undefined
    redraw()
  }).observe(canvas)
  document.addEventListener('visibilitychange',()=>{ then = undefined; redraw() })
  canvas.addEventListener('webglcontextlost',e=>e.preventDefault())
  canvas.addEventListener('webglcontextrestored',()=>{ render = createScene(gl); size() })
  toggle.hidden = false
  toggle.addEventListener('click',()=>setPlaying(!playing))
  const clamp = a=>Math.max(-1.38,Math.min(.96,a))
  canvas.addEventListener('pointerdown', event=>{
    canvas.setPointerCapture(event.pointerId)
    drag = [event.clientX,event.clientY,angle,tilt]
  })
  canvas.addEventListener('pointermove', event=>{
    if (!drag) return
    angle = drag[2]+(event.clientX-drag[0])*.011
    tilt = clamp(drag[3]+(event.clientY-drag[1])*.006)
    redraw()
  })
  canvas.addEventListener('lostpointercapture',()=>{ drag = null; then = undefined; redraw() })
  canvas.addEventListener('keydown',e=>{
    if (!['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'].includes(e.key)) return
    e.preventDefault()
    if (e.key==='ArrowUp' || e.key==='ArrowDown') tilt=clamp(tilt+(e.key==='ArrowUp' ? -.18 : .18))
    else angle += e.key==='ArrowLeft' ? -.2 : .2
    redraw()
  })
  motion.addEventListener('change',()=>setPlaying(!motion.matches))
  setPlaying(playing)
  size()
}

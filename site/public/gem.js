// A brilliant cut defined by half-spaces. The shader follows the refracted
// ray to each successive facet and gathers a moving studio reflection.
const canvas = document.querySelector('#crystal')
const stage = document.querySelector('.specimen')
const motion = matchMedia('(prefers-reduced-motion: reduce)')
const switcher = stage.querySelector('.mode')
let initialized = false
function showModel(state) {
  if (switcher) {
    stage.dataset.view = state ? 'model' : 'print'
    stage.querySelector('.art').hidden = !state
    switcher.textContent = state ? 'Show print ↙' : 'View in 3D ↗'
    stage.querySelector('.figure-name').textContent = state ? 'Drag to turn' : 'Fig. 01   /   Brilliant cut'
  }
  if (state && !initialized) {
    const gl = canvas.getContext('webgl2', {
      alpha: true, antialias: false, premultipliedAlpha: false, preserveDrawingBuffer: true
    })
    if (gl) mount(gl)
    else if (switcher) {
      showModel(false)
      switcher.hidden = true
      return
    }
    initialized = true
  }
}
if (switcher) {
  if (window.WebGL2RenderingContext) switcher.hidden = false
  switcher.onclick = ()=>showModel(stage.dataset.view==='print')
} else showModel(true)

function mount(gl) {
  const vertex = `#version 300 es
    out vec2 uv;
    void main() {
      uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2) * 2.0 - 1.0;
      gl_Position = vec4(uv, 0., 1.);
    }`
  const fragment = `#version 300 es
    precision highp float;
    in vec2 uv;
    out vec4 color;
    const int N = 57;
    uniform vec4 planes[N];
    uniform mat3 world;
    uniform float light;

    // Convex clipping, tracking the two closest exits for polished seams.
    vec3 intersect(vec3 o, vec3 d, bool inside, out float t, out float edge) {
      vec3 n = vec3(0.);
      float near = -100., far = 100., second = 100.;
      for (int i=0; i<N; ++i) {
        vec4 facet = planes[i];
        float cosI = dot(d, facet.xyz);
        float q = (facet.w - dot(o,facet.xyz)) / cosI;
        if (cosI > 0.) {
          second = min(second, max(far, q));
          if (q < far) {
            far = q;
            if (inside) n = -facet.xyz;
          }
        } else if (!inside && q > near) {
          near = q;
          n = facet.xyz;
        }
      }
      t = inside ? far : near;
      edge = inside ? second - far : far - near;
      if (far < near || t < 0.) return vec3(0.);
      return n;
    }

    float square(float x) { return x*x; }
    float panel(vec3 d, vec3 dir, float h, float w) {
      vec3 f = normalize(dir);
      vec3 r = normalize(cross(f,vec3(0.,1.,0.)));
      vec3 u = cross(r,f);
      float k = dot(d,f);
      if (k < 0.05) return 0.;
      vec2 p = abs(vec2(dot(d,r),dot(d,u)) / k) / vec2(w,h);
      return 1. - smoothstep(.85,1.05,max(p.x,p.y));
    }
    float studio(vec3 d) {
      return .065 + 2.5 * max(0., d.y+.14) * (.3+abs(d.x)) +
        17. * panel(d, vec3(-.78,.8,.12), .25, .84) +
        10. * panel(d, vec3(.96,.3,-.1), .68,.09) +
        7. * panel(d, vec3(-.7,-.56,-.25), .11,.46) +
        11. * panel(d, vec3(.1,.15,-1.), .46,.76) +
        5. * panel(d, vec3(.27,-.9,.1), .2,.7);
    }
    vec3 shade(vec2 p) {
      mat3 inv = transpose(world);
      vec3 o = inv * vec3(0.,-.17,4.7);
      vec3 d = inv * normalize(vec3(p*1.29, -4.7));
      float t, edge;
      vec3 n = intersect(o,d,false,t,edge);
      if (dot(n,n) < .1) return vec3(-1.);
      vec3 hit = o+t*d, viewRay = world*reflect(d,n);
      float rim = 1.-abs(dot(n,d));
      float gloss = panel(viewRay,vec3(-.7+light,.85,.56),.16,.74);
      gloss += .72*panel(viewRay,vec3(.8,.55+light,.25),.7,.038);
      gloss += .29*panel(viewRay,vec3(-.82,-.16,0.),.32,.16);
      gloss += .32*pow(max(viewRay.y,0.),9.);
      gloss *= .25 + .95*clamp(.62+hit.x*.47+hit.y*.62,0.,1.);
      vec3 col = vec3(.028,.001,.004) + vec3(.9,.065,.105)*square(rim);
      float line = exp(-abs(edge)*90.);
      col += vec3(1.,.19,.28)*line;
      float brightness = .012;
      float fire = 0.;
      const float ior = 1.77;
      d = refract(d,n,1./ior);
      vec3 ray = d;
      float energy = 1.;
      float depth = 0.;
      for (int j=0; j<7; ++j) {
        n = intersect(hit+d*.0001,d,true,t,edge);
        if (dot(n,n) < .1) break;
        hit += d*(t+.0001);
        depth += t;
        vec3 exitRay = refract(d,n,ior);
        float transmission = dot(exitRay,exitRay);
        if (transmission > .5) {
          vec3 r = world*exitRay;
          float caustic = studio(r);
          brightness += energy*caustic*exp(-.38*depth);
          fire += energy * caustic * exp(-3.45*depth);
          energy *= .18;
        }
        float shard = exp(-edge*65.);
        brightness += energy * (.032 + .029*dot(world*n,vec3(-.52,-.8,-.25)) + .5*shard);
        fire += energy * shard * .08;
        d = reflect(d,n);
        energy *= .85;
      }
      float l = brightness;
      col += vec3(1.28, .013, .055) * pow(max(l*.66,.0),1.18);
      col += vec3(1.3,.38,.22) * fire + vec3(.092,.006,.024)*abs(ray.y);
      col += vec3(1.,.2,.29) * pow(max(.001,viewRay.y),4.)*.45;
      col += vec3(1.8,1.04,1.13) * gloss;
      col = 1.-exp(-col*vec3(1.55,.87,.91));
      col = pow(col,vec3(1.09,.95,.98));
      col += vec3(.12,.35,.35) * gloss;
      float band = panel(viewRay,vec3(-.7+light,.9,.56),.019,.86);
      col += vec3(.88,.67,.62)*band;
      col += vec3(.14,.03,.02)*pow(1.-abs(dot(world*ray,vec3(0.,1.,0.))),7.);
      return col;
    }
    void main() {
      vec2 p = uv;
      if (dot(p,p) > 1.11) { color=vec4(0.); return; }
      vec3 c = shade(p);
      if (c.r < 0.) { color = vec4(0.); return; }
      float grain = fract(52.982 * fract(dot(gl_FragCoord.xy, vec2(.06711,.005837))));
      color = vec4(c+(grain-.5)*.048,1.);
    }`

  function compile(kind, source) {
    const shader = gl.createShader(kind)
    gl.shaderSource(shader, source)
    gl.compileShader(shader)
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
      throw new Error(gl.getShaderInfoLog(shader))
    }
    return shader
  }
  const program = gl.createProgram()
  gl.attachShader(program, compile(gl.VERTEX_SHADER, vertex))
  gl.attachShader(program, compile(gl.FRAGMENT_SHADER, fragment))
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  const planes = [0,1,0,.46]
  const ring = (count, slope, radius, offset) => {
    const k = 1 / Math.hypot(1, slope)
    for (let i=0; i<count; i++) {
      const theta = Math.PI * 2 * (i + offset) / count
      planes.push(Math.cos(theta)*k, slope*k, Math.sin(theta)*k, radius*k)
    }
  }
  ring(8, 1.04, 1.03, .5)
  ring(8, 1.37, 1.158, 0)
  ring(16, .32, .995, .5)
  ring(8, -.92, 1.019, 0)
  ring(16, -.76, .998, .5)
  gl.uniform4fv(gl.getUniformLocation(program, 'planes[0]'), planes)
  const loc = gl.getUniformLocation(program,'world')
  const lamp = gl.getUniformLocation(program,'light')
  let angle = Number(canvas.dataset.angle ?? .09), tilt = Number(canvas.dataset.tilt ?? .38)
  const lean = Number(canvas.dataset.lean ?? -.32)
  let spin = 0, then = 0, frame, drag, visible = true
  let playing = !motion.matches, active = false
  let timer
  const toggle = stage.querySelector('.motion')
  const setLabel = () => {
    toggle.textContent = playing ? 'Ⅱ Pause' : '▷ Rotate'
    toggle.setAttribute('aria-label',playing ? 'Pause rotation' : 'Rotate gem')
  }
  const redraw = () => {
    if (visible && !document.hidden && !frame) frame = requestAnimationFrame(draw)
  }
  function draw(now) {
    frame = null
    if (!visible || document.hidden) return
    const dt = Math.min(80, now-then)
    if (then && dt<33 && !active && playing) return redraw()
    then = now
    if (playing && !drag) spin += dt/1000
    const a = tilt + .072*Math.sin(spin*.7)
    const b = angle + spin*.188
    const c = lean + .068*Math.cos(spin*.58)
    const [x,y,z] = [a,b,c].map(Math.sin)
    const [u,v,w] = [a,b,c].map(Math.cos)
    // Rz(c) Rx(a) Ry(b), column-major.
    gl.uniformMatrix3fv(loc,false,[
      w*v-z*x*y, z*v+w*x*y, -u*y,
      -z*u, w*u, x,
      w*y+z*x*v, z*y-w*x*v, u*v
    ])
    gl.uniform1f(lamp, .22*Math.sin(spin*.71))
    gl.drawArrays(gl.TRIANGLES,0,3)
    if (!canvas.classList.contains('ready')) canvas.classList.add('ready')
    if (playing && !drag) redraw()
  }
  const size = () => {
    const n = Math.min(Number(canvas.dataset.limit || 960), Math.round(canvas.clientWidth*Math.min(devicePixelRatio,1.5)))
    if (!n) return
    canvas.width = canvas.height = n
    gl.viewport(0,0,n,n)
    redraw()
  }
  new ResizeObserver(size).observe(canvas)
  new IntersectionObserver(([entry]) => { visible = entry.isIntersecting; redraw() }).observe(canvas)
  document.addEventListener('visibilitychange',redraw)
  toggle.hidden = false
  toggle.addEventListener('click', () => { playing = !playing; setLabel(); redraw() })
  canvas.addEventListener('pointerdown', event => {
    canvas.setPointerCapture(event.pointerId)
    drag = [event.clientX, event.clientY, angle, tilt]
  })
  canvas.addEventListener('pointermove', event => {
    if (!drag) return
    angle = drag[2]+(event.clientX-drag[0])*.012
    tilt = Math.max(-1,Math.min(1.55,drag[3]+(event.clientY-drag[1])*.008))
    active = true
    clearTimeout(timer)
    timer = setTimeout(()=>active=false,180)
    redraw()
  })
  canvas.addEventListener('lostpointercapture', () => { drag = null; redraw() })
  canvas.addEventListener('keydown',e=>{
    if (!['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'].includes(e.key)) return
    e.preventDefault()
    if (e.key==='ArrowUp' || e.key==='ArrowDown') tilt += e.key==='ArrowUp' ? -.18 : .18
    else angle += e.key==='ArrowLeft' ? -.2 : .2
    redraw()
  })
  motion.addEventListener('change', () => { playing = !motion.matches; setLabel(); redraw() })
  setLabel()
  size()
}

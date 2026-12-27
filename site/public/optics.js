// Shared scene for the interactive cut and offline film plates. World units
// are girdle radii. Y is up, the camera looks down -Z and the sensor is at 0.
export const facets = (() => {
  const planes = [0,1,0,.424]
  const ring = (count, slope, distance, offset) => {
    const k = 1 / Math.hypot(1, slope)
    for (let i=0; i<count; i++) {
      const a = Math.PI * 2 * (i + offset) / count
      planes.push(Math.cos(a)*k, slope*k, Math.sin(a)*k, distance*k)
    }
  }
  // Table, bezels, stars, upper halves, pavilion mains, lower halves.
  ring(8, 1.116, 1.028, 0)
  ring(8, 1.682, 1.226, .5)
  ring(16, .87, 1.003, .5)
  ring(8, -.94, .9765, 0)
  ring(16, -.86, .9593, .5)
  // A narrow polished belt catches the strip lights when the crown turns.
  ring(16, 0, Math.cos(Math.PI/16), .5)
  return new Float32Array(planes)
})()

export function rotation(tilt, azimuth, lean) {
  const [x,y,z] = [tilt,azimuth,lean].map(Math.sin)
  const [u,v,w] = [tilt,azimuth,lean].map(Math.cos)
  return new Float32Array([
    w*v-z*x*y, z*v+w*x*y, -u*y,
    -z*u, w*u, x,
    w*y+z*x*v, z*y-w*x*v, u*v
  ])
}

// One full revolution, two spray orbits and eight drips. Wrap before
// sending seconds to the GPU so long-running tabs keep sub-frame precision.
export const cycleSeconds = 32
export function pose(t=0) {
  t %= cycleSeconds
  const a = t * Math.PI / 8
  return {
    tilt: .247 + .054 * Math.cos(a),
    azimuth: .071 + a*.5,
    lean: .399 + .066 * Math.sin(a),
    lamp: .34 * Math.sin(2*a) - .08,
    height: .163 + .022 * Math.sin(2*a),
    exposure: 1,
    lens: [1.38,1.38,0,0],
    time: t
  }
}

export const vertex = `#version 300 es
precision highp float;
uniform vec4 lens;
out vec2 sensor;
void main() {
  vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2) * 2.0 - 1.0;
  gl_Position = vec4(p,0.,1.);
  sensor = p*lens.xy + lens.zw;
}`

const studio = `
uniform mat3 world;
uniform vec4 light; // travel, elevation of stone, exposure, seconds
uniform vec4 lens;
const vec3 EYE = vec3(0.,0.,4.85);
const vec3 PAPER = vec3(1.,.898,.756);
const vec3 SCARLET = vec3(1.,.009,.023);

float sat(float x) {return clamp(x,0.,1.);}
float sq(float x) {return x*x;}
float noise(vec2 p) {
  vec3 h = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
  h += dot(h,h.yzx+33.33);
  return fract((h.x + h.y) * h.z);
}
float grain(vec2 screen) {
  vec2 p = floor(screen);
  return (noise(p) + noise(floor(p*.504)) - 1.) * .053;
}
vec2 project(vec3 p) {return p.xy*EYE.z/(EYE.z-p.z);}
vec2 onCard(vec3 ray, vec3 dir) {
  vec3 f = normalize(dir);
  vec3 r = normalize(vec3(-f.z,0.,f.x));
  vec3 u = cross(r,f);
  float k = dot(ray,f);
  if (k < .02) return vec2(50.);
  return vec2(dot(ray,r),dot(ray,u)) / k;
}
float silk(vec3 ray, vec3 dir, float width, float height, float soft) {
  vec2 p = abs(onCard(ray,dir)) / vec2(width,height);
  return 1.-smoothstep(1.-soft,1.+soft,max(p.x,p.y));
}

// Glossy, absorptive liquid. The narrow white ribbons and red backlight
// reflect the same studio as the stone, with a softer, darker body.
vec3 wet(vec3 n, vec3 d, vec3 p) {
  vec3 r = reflect(d,n);
  float rim = 1.-sat(dot(n,-d));
  vec3 refl = normalize(r + .28 * p);
  float key = silk(refl,vec3(-.74+light.x,.77,.18),.93,.19,.14);
  float strip = silk(refl,vec3(.89,.33,.21),.15,1.35,.21);
  float glint = silk(refl,vec3(-.91,.51,.89),.14,.085,.34);
  float back = silk(refl,vec3(.3,-.64,-1.),.74,.48,.7);
  float edge = silk(refl,vec3(-.79,-.12,-.81),.44,.62,.3);
  float red = .095 + .21*sat(n.y+.25) + .56*back + .38*rim;
  red += .48*pow(sat(dot(n,vec3(.35,-.85,.37))),5.);
  vec3 wine = vec3(red,.003+red*red*.031,.014+.056*red*red);
  wine += vec3(.5,.015,.012)*edge;
  wine += vec3(.36,.025,.038) * pow(sat(r.y),3.);
  vec3 white = PAPER*(.95*key+.78*strip+1.72*glint+.27*sq(rim));
  return min(vec3(1.),wine + white) * light.z;
}
`

export const crystal = `#version 300 es
precision highp float;
in vec2 sensor;
out vec4 color;
${studio}
const int N = ${facets.length/4};
uniform vec4 planes[N];

// Clip a ray against all facet half-spaces. The second nearest face gives
// the distance to a facet boundary for a fine polished bevel.
vec3 clipGem(vec3 o, vec3 d, bool inside, out float t, out float edge) {
  vec3 n = vec3(0.);
  float lo = -100., hi = 100., lo2=-100., hi2 = 100.;
  for (int i=0; i<N; ++i) {
    vec4 f = planes[i];
    float k = dot(d, f.xyz);
    float q = (f.w-dot(o,f.xyz)) / (abs(k)<1e-7 ? 1e-7 : k);
    if (k>0.) {
      hi2 = min(hi2, max(hi,q));
      if (q < hi) {
        hi = q;
        if (inside) n = -f.xyz;
      }
    } else if (!inside) {
      lo2 = max(lo2, min(lo,q));
      if (q>lo) {lo=q; n=f.xyz;}
    }
  }
  t = inside ? hi : lo;
  edge = inside ? hi2-hi : min(lo-lo2,hi-lo);
  if (hi < lo || t < 0.) return vec3(0.);
  return n;
}

float boxLight(vec3 r) {
  float side = silk(r,vec3(-.83,.64,.12),.58,.34,.12);
  float back = silk(r,vec3(.1,.1,-1.),.89,.64,.26);
  float strip = silk(r,vec3(.97,.34,-.28),.09,1.18,.1);
  float floorLight = silk(r,vec3(-.59,-.72,-.34),.67,.19,.22);
  float fill = .44*sat(r.y+.35) * (.32+abs(r.x));
  return .003 + fill + 8.*side + 2.8*back + 9.*strip + 7.*floorLight;
}

vec3 jewel(vec3 eye, vec3 view, out vec3 surface) {
  mat3 inv = transpose(world);
  vec3 o = inv * eye, d = inv * view;
  float t, edge;
  vec3 n = clipGem(o,d,false,t,edge);
  if (dot(n,n)<.1) return vec3(-1.);
  vec3 hit = o + d*t;
  vec3 p = world*hit;
  surface = p;
  vec3 r = world*reflect(d,n);
  float rim = 1.-sat(-dot(n,d));
  float fresnel = .077 + .923*pow(rim,5.);
  float hair = exp(-max(0.,edge)*330.);
  vec3 refl = normalize(r + .286*p);
  vec3 strip = vec3(-.78+light.x,.88,.52);
  float key = silk(refl,strip,.75,.137,.08);
  float line = silk(refl,strip,.85,.024,.14);
  float card = silk(refl,vec3(.85,.39+light.x,.3),.041,.68,.08);
  float bounce = silk(refl,vec3(-.82,-.16,.12),.34,.13,.23);
  float sheen = clamp(.58 + .56*p.x + .81*p.y,.06,1.);
  float gloss = (key*.91+line*1.2+card*1.1+bounce*.61)*sheen;
  vec3 skin = vec3(.038,.001,.002) + SCARLET * (.27*sq(rim)+.38*pow(max(r.y,0.),7.));
  skin += vec3(1.,.48,.38)*hair*(.24+.8*sat(.56+p.y*.6-p.x*.44));

  // Follow the transmitted path through internal reflections. Green and
  // blue decay faster than red as optical distance through corundum grows.
  const float index = 1.768;
  d = refract(d,n,1./index);
  vec3 energy = vec3(1.);
  vec3 fire = vec3(0.);
  for (int j=0; j<7; ++j) {
    n = clipGem(hit+d*.00015,d,true,t,edge);
    if (dot(n,n)<.1) break;
    hit += d*(t+.00015);
    vec3 transmitted = refract(d,n,index);
    energy *= exp(-vec3(.455,3.73,3.16)*t);
    if (dot(transmitted,transmitted)>.5) {
      float thru = boxLight(world*transmitted);
      float fr = .077+.923*pow(1.-sat(-dot(d,n)),5.);
      fire += energy * vec3(1.38,.84,.67) * thru * (1.-fr);
      energy *= fr;
      if (energy.r<.025) break;
    }
    float spark = exp(-max(0.,edge)*148.);
    fire += energy * (.003 + .41*spark) * vec3(1.,.064,.038);
    d = reflect(d,n);
  }
  vec3 c = skin + fire*(1.-fresnel);
  c += vec3(.12,.003,.007)*sat(p.y+.28);
  c = 1.-exp(-c*vec3(1.76,.88,.86));
  c = pow(c,vec3(1.04,.8,.86));
  c += vec3(.08,.009,.014)*pow(sat(r.y+.1),2.);
  c += PAPER * (gloss + sq(fresnel)*.14);
  return min(c,vec3(1.)) * light.z;
}
// A local signed-distance field hangs from the culet. The column narrows,
// breaks and recoils, then the free drop rings down under surface tension.
// The motion is a deterministic approximation, evaluated at shutter time.
float fuse(float a, float b, float k) {
  float h = max(k-abs(a-b),0.)/k;
  return min(a,b)-h*h*k*.25;
}
struct Drip {
  float growth;
  float pinch;
  float lengthY;
  float size;
  float elongation;
  float satellite;
  float seconds;
};
Drip grow(float time) {
  float p = mod(time+2.44,4.);
  float flow = smoothstep(0.,2.59,p);
  float pinch = sat((p-2.37)/.57);
  float fly = max(0.,p-2.94);
  float dy = .015 + .13*flow*flow + .164*pinch*pinch + .575*fly + 2.52*fly*fly;
  float size = .024+.079*flow;
  float stretch = 1.+.18*smoothstep(0.,1.,pinch)*(1.+16.*fly)*exp(-16.*fly)*cos(25.*fly);
  return Drip(smoothstep(0.,.92,p),pinch,dy,size,stretch,.162+.28*fly+2.28*fly*fly,fly);
}
// A tangent joins the small crown to the belly without a seam in the
// reflected light. Measure along the common normal between the two arcs.
float pear(vec2 p, float height, float crown, float radius) {
  float slope = (radius-crown)/height;
  if (slope>=1.) return length(p-vec2(0.,height))-radius;
  float side = sqrt(1.-slope*slope);
  float along = dot(p,vec2(slope,side));
  if (along<0.) return length(p)-crown;
  if (along>height*side) return length(p-vec2(0.,height))-radius;
  float u = along/(height*side);
  float waist = .042*height*side*side*side*sq(4.*u*(1.-u));
  return dot(p,vec2(side,-slope))-crown+waist;
}
float liquidSurface(vec3 q, Drip d) {
  float r = length(q.xz);
  float y = -q.y;
  float cap = length(vec2(r,y+.012))-.034;
  float pull = smoothstep(.14,1.,d.pinch);
  float crown = mix(.033,.008,pull);
  float h = (d.lengthY-.153*pull)/d.elongation;
  // After release, draw the point back into the drop under surface tension.
  h = mix(fuse(h,.134,.014),.8*d.size,smoothstep(0.,.21,d.seconds));
  vec2 local = vec2(r*sqrt(d.elongation),(y-d.lengthY)/d.elongation+h);
  // At wrap the old bulb is below the frame. Start the new one inside
  // the permanent meniscus, with no change to its outline or normals.
  float seed = .085*(1.-d.growth);
  float bulb = pear(local,h,crown,d.size)+seed;
  // Pull the filament back into the tip instead of deleting it at release.
  float recoil = smoothstep(0.,.085,d.seconds);
  float neck = crown*(1.-.64*smoothstep(.82,1.,d.pinch));
  float endY = .153*pull*(1.-recoil);
  float thread = length(vec2(r,y-clamp(y,0.,endY)))-neck+seed+.042*smoothstep(.84,1.,recoil);
  float liquid = fuse(fuse(cap,thread,.019),bulb,.024);
  float tail = length(vec2(r,y-d.satellite))-.014*smoothstep(0.,.14,d.seconds);
  return d.seconds>0. ? min(liquid,tail) : liquid;
}
vec3 pendant(vec3 ray, vec3 root, out float depth) {
  Drip drop = grow(light.w);
  vec3 o = EYE-root;
  float t = (-.132-o.z)/ray.z;
  float start = (.132-o.z)/ray.z;
  vec3 q = o+ray*start;
  for (int i=0; i<33; i++) {
    float ds = liquidSurface(q,drop);
    if (ds<.0007) {
      vec2 e = vec2(.00039,0.);
      vec3 n = normalize(vec3(
        liquidSurface(q+e.xyy,drop)-liquidSurface(q-e.xyy,drop),
        liquidSurface(q+e.yxy,drop)-liquidSurface(q-e.yxy,drop),
        liquidSurface(q+e.yyx,drop)-liquidSurface(q-e.yyx,drop)));
      depth = q.z+root.z;
      return wet(n,ray,q+root);
    }
    start += ds*.84;
    if (start>t) break;
    q = o+ray*start;
  }
  return vec3(-1.);
}

// Offset-print registration lines and variable-size halftone dots. Evaluate
// in sensor coordinates to leave the plate still as the ruby moves.
float printMark(vec2 p) {
  vec2 v=mat2(.845,-.535,.535,.845)*p;
  float alpha = 0.;
  float rough = noise(floor(gl_FragCoord.xy*.82));
  float a = length(v/vec2(1.39,.75));
  float b = length((v+vec2(.04,.06))/vec2(1.28,.945));
  float c = length((v-vec2(.12,.17))/vec2(1.55,.61));
  float dashes = sin(172.*atan(v.y,v.x)+8.*rough*.12);
  alpha += (.36+.36*step(.16,dashes)) * exp(-abs(a-1.)*224.);
  alpha += (.12+.85*step(-.24,dashes)) * exp(-abs(b-1.)*260.);
  alpha += .28*exp(-abs(c-1.)*380.);
  // A diagonal ink throw on both sides with a sharp falloff at the edges.
  vec2 q = v*vec2(38.,37.);
  vec2 cell = floor(q);
  float ink = noise(cell);
  float w = exp(-sq((v.y+.29+.17*sin(v.x*4.5))/.159)) * smoothstep(.56,.98,v.x);
  w += .64*exp(-sq((v.y-.286+.15*sin(v.x*5.))/.104)) * smoothstep(.74,1.12,-v.x);
  float size = (.46+.35*ink)*w;
  float r=length(fract(q)-.5+(ink-.5)*.14);
  alpha += (.63+.35*ink)*(1.-smoothstep(size-.045,size+.1,r))*sat(w*5.);
  if (rough>.965 && ink>.41) alpha += .38*w;
  return sat(alpha*(.64+rough*.7))*(1.-smoothstep(1.22,1.378,max(abs(p.x),abs(p.y))));
}

void main() {
  vec3 center = vec3(0.,light.y,0.);
  vec3 view = normalize(vec3(sensor,-EYE.z));
  vec3 tip = center+world*vec3(0.,-1.039,0.);
  vec3 surface = vec3(0.);
  vec2 uv = sensor-center.xy;
  vec3 c = vec3(-1.);
  if (dot(uv,uv) < 1.365) c = jewel(EYE-center,view,surface);
  float depth = c.r<0. ? -5. : surface.z;
  vec2 q = sensor-project(tip);
  if (abs(q.x)<.164 && q.y<.18) {
    float z = -5.;
    vec3 blood = pendant(view,tip,z);
    if (blood.r>=0. && z>depth) { c=blood; depth=z; }
  }
  if (c.r<0.) {
    float ink = printMark(sensor);
    if (ink<.004) discard;
    gl_FragDepth = .99;
    color = vec4(vec3(.95,.03,.06)*light.z,ink);
    return;
  }
  gl_FragDepth = .5-depth*.14;
  color = vec4(c+grain(gl_FragCoord.xy),1.);
}`
function link(gl, vs, fs) {
  const program = gl.createProgram()
  for (const [kind, source] of [[gl.VERTEX_SHADER,vs],[gl.FRAGMENT_SHADER,fs]]) {
    const shader = gl.createShader(kind)
    gl.shaderSource(shader, source)
    gl.compileShader(shader)
    if (!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader))
    gl.attachShader(program,shader)
    gl.deleteShader(shader)
  }
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  const location = name=>gl.getUniformLocation(program,name)
  const world = location('world'), light = location('light'), lens = location('lens')
  const planes = location('planes[0]')
  if (planes !== null) gl.uniform4fv(planes,facets)
  return (frame,matrix)=>{
    gl.useProgram(program)
    if (world !== null) gl.uniformMatrix3fv(world,false,matrix)
    gl.uniform4fv(light,[frame.lamp,frame.height,frame.exposure,frame.time])
    gl.uniform4fv(lens,frame.lens)
  }
}

export function createScene(gl) {
  const gem = link(gl,vertex,crystal)
  const spray = link(gl,beads,beadSurface)
  gl.enable(gl.DEPTH_TEST)
  gl.depthFunc(gl.LEQUAL)
  return frame=>{
    const matrix = rotation(frame.tilt,frame.azimuth,frame.lean)
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)
    gem(frame,matrix)
    gl.drawArrays(gl.TRIANGLES,0,3)
    spray(frame,matrix)
    gl.drawArraysInstanced(gl.TRIANGLES,0,3,152)
  }
}
// A broken wave of satellite drops moving along a tilted orbit. Project
// position and velocity before stretching each drop along its own tangent.
// The depth buffer puts the return path behind the gem.
const beads = `#version 300 es
precision highp float;
${studio}
out vec2 uv;
flat out vec4 shape;
flat out vec3 eyePos;
flat out vec2 heading;
flat out float thickness;

vec3 path(float a, float radius, float lift, float sway) {
  float x = cos(a)*radius;
  return vec3(x, -.083 + .53*x - .446*sin(a) + lift + .086*sin(3.*a+sway), sin(a)*1.007);
}
void main() {
  vec2 v = vec2((gl_VertexID << 1) & 2,gl_VertexID & 2)*2.-1.;
  float id = float(gl_InstanceID);
  float h = noise(vec2(id+4.,86.));
  float j = noise(vec2(38.,id+1.));
  float k = noise(vec2(id-37.,1.));
  float size = .005 + pow(h,5.)*.038;
  float lane = .96+(j-.2)*.2;
  float lift = (k-.5)*.31;
  float a = id*2.4+(j-.5)*.22-light.w*.39269908;
  float stretch = 1.08+sq(j)*.6;
  float bend = (k-.5)*.16;
  if (id<6.) {
    a = 1.05*id+.17-.39269908*light.w;
    size = .034+.032*h;
    lift = .05*k;
    stretch += 1.2;
    bend = .14;
  }
  if (id>=96.) {
    size *= .424;
    lane += .09;
    lift *= 2.;
  }
  // Tiny globules separate into a fan around the two outside arcs.
  float beat = light.w * 1.5707963 + 6.28*k;
  lane += .041*sin(beat);
  lift += .028*sin(2.*beat);
  vec3 center = path(a,lane,lift,.9);
  vec2 p = project(center);
  vec2 dir = project(path(a-.012,lane,lift,.9))-p;
  float mask = .23+.77*smoothstep(.15,.915,abs(cos(a)));
  size *= mask;
  heading = normalize(dir);
  vec2 across = vec2(-heading.y,heading.x);
  float s = size*EYE.z/(EYE.z-center.z);
  vec2 xy = p+s*(v.x*heading*stretch+v.y*across*1.52);
  gl_Position = vec4((xy-lens.zw)/lens.xy,0.,1.);
  uv = v*vec2(1.,1.52);
  eyePos = center;
  thickness = size;
  shape = vec4(stretch,bend,.075*sin(beat),.12+j*.16);
}
`
const beadSurface = `#version 300 es
precision highp float;
${studio}
in vec2 uv;
flat in vec4 shape;
flat in vec3 eyePos;
flat in vec2 heading;
flat in float thickness;
out vec4 color;
void main() {
  float x=uv.x;
  float width=1.+shape.w*x;
  float y=(uv.y-shape.y*x*x-shape.z)/width;
  float q=x*x+y*y;
  if (q>1.) discard;
  float z=sqrt(1.-q);
  vec2 across = vec2(-heading.y,heading.x);
  float nx=(x-y*(2.*shape.y*x+shape.w*y)/width)/shape.x;
  vec2 normal = nx*heading + y*across/width;
  vec3 p = eyePos+thickness*vec3(heading*shape.x*x+across*uv.y,z);
  vec3 ray=normalize(p-EYE);
  vec3 n=normalize(vec3(normal,z)-vec3(ray.xy*.41*z,0.));
  vec3 col=wet(n,ray,p);
  col += SCARLET*.23*sat(dot(n,vec3(.5,-.8,.3))) * light.z;
  gl_FragDepth = .5 - p.z*.14;
  color=vec4(col+grain(gl_FragCoord.xy),1.);
}
`

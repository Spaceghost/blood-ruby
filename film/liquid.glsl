// A narrow sheet curving round the girdle. The pressure wave modulates the
// sheet cross-section and pulls detached filaments along its outer edge.
uniform vec4 splash; // amount, roll, pitch, phase
vec3 current(vec3 p) {
  vec3 o=p-vec3(0.,light.y-.11,0.);
  float c=cos(splash.y),s=sin(splash.y);
  float x=o.x*c+o.y*s;
  float y=o.y*c-o.x*s;
  return vec3(x,y*cos(splash.z)+o.z*sin(splash.z),o.z*cos(splash.z)-y*sin(splash.z));
}
float stream(vec3 q){
  float r=length(q.xz);
  float angle=atan(q.z,q.x);
  float a=angle+splash.w;
  float pressure=.5+.5*sin(a*3.-1.2);
  float lift=sin(a*6.)*.021+.046*cos(a*3.);
  float bend=.042*sin(a*5.)-.027*sin(a*3.);
  float ridge=1.077+bend+.088*pressure;
  float x=r-ridge,y=q.y-lift;
  float edge=sin(a*12.+.6)*.018+sin(a*27.-.14)*.01;
  float fullness=pow(pressure,4.);
  float w=splash.x*(.013+.046*pressure+.044*fullness+edge*.59);
  float taper=sat((cos(a-.15)+.93)*7.)*sat((cos(a*2.+1.)+.91)*6.);
  float center=length(vec2(x*.93,(y-.33*x)*1.26))-w*taper;
  float vein=length(vec2(x-.027+.093*cos(a*4.),y-.034-edge))-.26*w;
  float sheet=length(vec2((x-.033)*.68,(y+.029+edge*.37+x*.26)*2.23))-w*fullness;
  float stringy=length(vec2(x-.167-2.*edge,y-.12*pressure-.05*sin(4.*a)))-.019*fullness*splash.x;
  float d=min(fuse(center,sheet,.018),min(vein,stringy));
  return max(d,-taper*.305+.001);
}

vec3 jet(vec3 ray,inout float depth){
  vec3 o=current(EYE);
  vec3 d=current(EYE+ray)-o;
  if(abs(d.y)<.001)return vec3(-1.);
  float near=(-o.y-.22)/d.y;
  float far=(-o.y+.22)/d.y;
  if(near>far){float tmp=near;near=far;far=tmp;}
  float t=max(near,3.18);
  far=min(far,6.56);
  if(t>far)return vec3(-1.);
  vec3 q=o+d*t;
  for(int j=0;j<82;j++){
    float r=length(q.xz);
    float stepD=r<.91 || r>1.53 ? max(.004,abs(r-1.22)-.307) : stream(q);
    if(stepD<.0009){
      vec3 p=EYE+ray*t;
      if (p.z<=depth)return vec3(-1.);
      vec2 e=vec2(.00043,0.);
      vec3 n=normalize(vec3(
        stream(current(p+e.xyy))-stream(current(p-e.xyy)),
        stream(current(p+e.yxy))-stream(current(p-e.yxy)),
        stream(current(p+e.yyx))-stream(current(p-e.yyx))));
      depth=p.z;
      return wet(n,ray,p);
    }
    t+=max(.00075,stepD*.62);
    if(t>far)break;
    q=o+d*t;
  }
  return vec3(-1.);
}

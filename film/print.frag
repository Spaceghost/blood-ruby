#version 300 es
precision highp float;
uniform sampler2D source;
uniform vec4 spec; // width, height, time, grain frame
uniform vec4 look; // print density, flash, silk screen, ink bloom
in vec2 uv;
out vec4 color;

float sat(float x){return clamp(x,0.,1.);}
float hash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
vec3 plate(vec2 p){
    vec4 c=texture(source,p);
    return c.rgb*c.a;
}
vec3 bright(vec2 p){
    vec3 v=plate(p);
    return max(v-vec3(.61,.46,.44),vec3(0.));
}
float blur(vec2 p){
    vec2 i=floor(p),s=smoothstep(vec2(0.),vec2(1.),fract(p));
    return mix(mix(hash(i),hash(i+vec2(1,0)),s.x),
               mix(hash(i+vec2(0,1)),hash(i+1.),s.x),s.y);
}

void main(){
    vec2 p=(uv-.5)*vec2(1.777778,1.);
    vec2 px=gl_FragCoord.xy;
    vec2 stepSize=1./spec.xy;
    float tick=spec.w;
    vec2 gr=floor(px)+vec2(92.59,53.3)*tick;
    float grain=hash(gr)*.5+hash(floor(gr*.53))*.36+hash(floor(gr*.25))*.14-.5;
    float pulp=blur(p*55.+12.)-.45;
    float mist=blur(p*4.8+.4*spec.z)+.37*blur(p*13.8-.14*spec.z);
    float vignette=sat(1.25-dot(p,p)*1.07);
    float glow=sat(1.-length((p-vec2(.38,.08))*vec2(1.25,2.)));
    vec3 paper=vec3(.028,.021,.023)+vec3(.11,.002,.004)*glow*mist;
    float stripes=sin(940.*(p.y-p.x)*.67+grain*1.75+spec.z*5.);
    float hatch=pow(sat(stripes),3.)*smoothstep(.04,.51,p.x)*glow;
    float ink=smoothstep(.12,.52,p.x)*smoothstep(.0,.34,abs(p.y));
    float dotScreen=(1.-smoothstep(.03,.33,length(fract(p*vec2(252.,246.)+grain*.11)-.5)));
    paper.r+=look.z*(hatch*(.155+.62*mist)+ink*dotScreen*.17);
    vec4 orig=texture(source,uv);
    vec2 fringe=(uv-.5)*vec2(.00175,.00135);
    vec3 gem=vec3(plate(uv+fringe).r,orig.g*orig.a,plate(uv-fringe).b);
    vec3 c=paper*(1.-orig.a)+gem;
    vec3 halation=vec3(0.);
    vec3 flare=vec3(0.);
    // Long thin streak from the lamp and a softer red scattering halo.
    for(int i=1;i<=12;i++){
        float fi=float(i);
        float a=2.4*fi+hash(floor(px*.5))*.53;
        vec2 o=vec2(cos(a),sin(a))*stepSize*(1.6+.25*fi*fi);
        halation+=bright(uv+o)*(1.-fi*.043);
        vec2 streak=vec2(fi*fi*.00112,0.);
        flare+=(bright(uv+streak)+bright(uv-streak))*(1.-fi*.072);
    }
    c+=look.w*(halation*vec3(.129,.075,.048)+flare.ggg*vec3(.095,.043,.034));
    c*=.66+.38*vignette;
    c=pow(max(vec3(0.),c),vec3(1.14,1.07,1.06));
    // Flag the key on the type side of frame as the letterforms land.
    // The time of the simulated drop can differ from the camera clock.
    float sec=spec.w/60.;
    float title=smoothstep(4.14,4.74,sec)*(1.-smoothstep(7.46,7.86,sec))
               +smoothstep(36.12,36.67,sec);
    float turn=smoothstep(20.05,20.69,sec)*(1.-smoothstep(23.54,23.98,sec));
    c*=mix(1.,.07+.93*smoothstep(.388,.562,uv.x),title);
    c*=mix(1.,.15+.85*smoothstep(.27,.565,uv.x),turn);
    c*=look.x;
    c+=vec3(1.,.187,.106)*max(0.,look.y)*(.4+.6*mist);
    c=mix(c,vec3(.97,.872,.698),sat(look.y-1.));
    float dust=step(.9981,hash(floor(gr*.49)))*hash(gr*.5);
    float hair=step(.9995,hash(vec2(floor(px.x),floor(tick*.25))))*blur(vec2(px.y*.06,2.));
    c+=(grain*(.035+.086*sat(c.r+c.g))+.007*pulp+.13*dust+.027*hair)*sat(look.x+.28);
    color=vec4(c,1.);
}

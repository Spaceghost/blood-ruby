// Linux offscreen context for the same GLES 3 shaders used by WebGL2.
// Use the system EGL device list, with surfaceless Mesa as a fallback.
import {dlopen, getRawPointer} from 'node:ffi'
import {existsSync} from 'node:fs'
import {fileURLToPath} from 'node:url'

const i='i32', u='u32', p='ptr', v='void'
const sig=(result,...args)=>({return:result, arguments:args})
const ptr=s=>new BigUint64Array([getRawPointer(s)])
const exportsOf=(name,functions)=>dlopen(name,functions).functions
const egl=exportsOf('libEGL.so.1',{
  eglGetPlatformDisplay:sig(p,u,p,p),eglInitialize:sig(i,p,p,p),
  eglChooseConfig:sig(i,p,p,p,i,p),eglBindAPI:sig(i,u),
  eglCreatePbufferSurface:sig(p,p,p,p),eglCreateContext:sig(p,p,p,p,p),
  eglMakeCurrent:sig(i,p,p,p,p),eglGetError:sig(i),eglTerminate:sig(i,p)
})
const gl=exportsOf('libGLESv2.so.2',{
  glGetString:sig(p,u),glGetError:sig(u),
  glCreateShader:sig(u,u),glCompileShader:sig(v,u),glShaderSource:sig(v,u,i,p,p),
  glGetShaderiv:sig(v,u,u,p),glGetShaderInfoLog:sig(v,u,i,p,p),
  glCreateProgram:sig(u),glAttachShader:sig(v,u,u),glDeleteShader:sig(v,u),
  glLinkProgram:sig(v,u),glGetProgramiv:sig(v,u,u,p),glGetProgramInfoLog:sig(v,u,i,p,p),
  glGetUniformLocation:sig(i,u,p),glUniform4fv:sig(v,i,i,p),glUniformMatrix3fv:sig(v,i,i,u,p),
  glUseProgram:sig(v,u),glEnable:sig(v,u),glDepthFunc:sig(v,u),glClear:sig(v,u),
  glViewport:sig(v,i,i,i,i),glDrawArrays:sig(v,u,i,i),glDrawArraysInstanced:sig(v,u,i,i,i),
  glReadPixels:sig(v,i,i,i,i,u,u,p),glDisable:sig(v,u),
  glGenTextures:sig(v,i,p),glBindTexture:sig(v,u,u),glTexImage2D:sig(v,u,i,i,i,i,i,u,u,p),
  glTexParameteri:sig(v,u,u,i),glGenFramebuffers:sig(v,i,p),glBindFramebuffer:sig(v,u,u),
  glFramebufferTexture2D:sig(v,u,u,u,u,i),glCheckFramebufferStatus:sig(u,u),
  glGenRenderbuffers:sig(v,i,p),glBindRenderbuffer:sig(v,u,u),glRenderbufferStorage:sig(v,u,u,i,i),
  glFramebufferRenderbuffer:sig(v,u,u,u,u),glBlendFunc:sig(v,u,u),
  glBlendColor:sig(v,'f32','f32','f32','f32')
})

function context(width,height,device){
  const helper=fileURLToPath(new URL('./out/device.so',import.meta.url))
  const dev=device>=0 && existsSync(helper) ? exportsOf(helper,{film_device:sig(p,i)}).film_device(device) : 0n
  const display=egl.eglGetPlatformDisplay(dev ? 0x313f : 0x31dd,dev,0n)
  const require=ok=>{if(!ok) throw Error('EGL failed with code 0x'+egl.eglGetError().toString(16))}
  require(display)
  require(egl.eglInitialize(display,0n,0n))
  require(egl.eglBindAPI(0x30a0))
  const config=new BigUint64Array(1), count=new Int32Array(1)
  const attrs=new Int32Array([
    0x3033,1,0x3040,0x40, // PBUFFER, OpenGL ES 3
    0x3024,8,0x3023,8,0x3022,8,0x3021,8,0x3025,24,0x3038
  ])
  require(egl.eglChooseConfig(display,attrs,config,1,count) && count[0])
  const surface=egl.eglCreatePbufferSurface(display,config[0],new Int32Array([0x3057,width,0x3056,height,0x3038]))
  require(surface)
  const ctx=egl.eglCreateContext(display,config[0],0n,new Int32Array([0x3098,3,0x3038]))
  require(ctx)
  require(egl.eglMakeCurrent(display,surface,surface,ctx))
  return display
}

function status(get,object,flag) {
  const n=new Int32Array(1)
  get(object,flag,n)
  return n[0]
}
function log(get,object) {
  const error=Buffer.alloc(8192)
  get(object,error.length,0n,error)
  return error.toString().split('\0')[0]
}

export function offscreen(width,height,device=0,transform=s=>s) {
  if(!Number.isInteger(width)||!Number.isInteger(height)||Math.min(width,height)<1||Math.max(width,height)>8192)
    throw Error('Invalid frame dimensions')
  const display=context(width,height,device)
  const rgba=Buffer.alloc(width*height*4)
  const buffers=[]
  let shot
  const uniform=(program,name,vec)=>{
    const id=gl.glGetUniformLocation(program,name)
    if (id>=0) gl.glUniform4fv(id,vec.length/4,new Float32Array(vec))
  }
  gl.glViewport(0,0,width,height)
  return {
    TRIANGLES:4,VERTEX_SHADER:0x8b31,FRAGMENT_SHADER:0x8b30,COMPILE_STATUS:0x8b81,LINK_STATUS:0x8b82,
    DEPTH_TEST:0x0b71,LEQUAL:0x0203,COLOR_BUFFER_BIT:0x4000,DEPTH_BUFFER_BIT:0x0100,
    createShader:gl.glCreateShader,createProgram:gl.glCreateProgram,linkProgram:gl.glLinkProgram,
    shaderSource(shader,source){
      const bytes=Buffer.from(transform(source)+'\0')
      // The small pointer array below does not keep the pointed-to bytes alive.
      buffers.push(bytes)
      gl.glShaderSource(shader,1,ptr(bytes),0n)
    },
    getShaderParameter:(id,key)=>status(gl.glGetShaderiv,id,key),
    getProgramParameter:(id,key)=>status(gl.glGetProgramiv,id,key),
    getShaderInfoLog:id=>log(gl.glGetShaderInfoLog,id),
    getProgramInfoLog:id=>log(gl.glGetProgramInfoLog,id),
    getUniformLocation(id,name){
      const location=gl.glGetUniformLocation(id,name)
      return location<0 ? null : location
    },
    uniform4fv:(id,vec)=>gl.glUniform4fv(id,vec.length/4,new Float32Array(vec)),
    uniformMatrix3fv:(id,transpose,m)=>gl.glUniformMatrix3fv(id,1,Number(transpose),m),
    compileShader:gl.glCompileShader,attachShader:gl.glAttachShader,deleteShader:gl.glDeleteShader,
    enable:gl.glEnable,depthFunc:gl.glDepthFunc,useProgram(id){
      gl.glUseProgram(id)
      if(shot) { uniform(id,'filmEye',shot.eye); uniform(id,'splash',shot.splash) }
    },
    clear:gl.glClear,
    drawArrays:gl.glDrawArrays,drawArraysInstanced:gl.glDrawArraysInstanced,
    // Render the sharp scene into a texture with a depth buffer. The final
    // pass adds optical effects and integrates shutter samples in the pbuffer.
    plate(source){
      const fbo=new Uint32Array(1), depth=new Uint32Array(1), tex=new Uint32Array(1)
      gl.glGenTextures(1,tex)
      gl.glBindTexture(0xde1,tex[0])
      gl.glTexImage2D(0xde1,0,0x8058,width,height,0,0x1908,0x1401,0n)
      for(const attr of [0x2801,0x2800]) gl.glTexParameteri(0xde1,attr,0x2601)
      for(const attr of [0x2802,0x2803]) gl.glTexParameteri(0xde1,attr,0x812f)
      gl.glGenFramebuffers(1,fbo)
      gl.glBindFramebuffer(0x8d40,fbo[0])
      gl.glFramebufferTexture2D(0x8d40,0x8ce0,0xde1,tex[0],0)
      gl.glGenRenderbuffers(1,depth)
      gl.glBindRenderbuffer(0x8d41,depth[0])
      gl.glRenderbufferStorage(0x8d41,0x81a6,width,height)
      gl.glFramebufferRenderbuffer(0x8d40,0x8d00,0x8d41,depth[0])
      if(gl.glCheckFramebufferStatus(0x8d40)!==0x8cd5)throw Error('Incomplete camera buffer')
      const screen=this.createProgram()
      const vertex='#version 300 es\nprecision highp float;out vec2 uv;void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(uv*2.-1.,0.,1.);}'
      for(const [type,src] of [[this.VERTEX_SHADER,vertex],[this.FRAGMENT_SHADER,source]]){
        const id=this.createShader(type)
        this.shaderSource(id,src)
        this.compileShader(id)
        if(!this.getShaderParameter(id,this.COMPILE_STATUS))throw Error(this.getShaderInfoLog(id))
        this.attachShader(screen,id)
        this.deleteShader(id)
      }
      this.linkProgram(screen)
      if(!this.getProgramParameter(screen,this.LINK_STATUS))throw Error(this.getProgramInfoLog(screen))
      return (draw,frame,sample)=>{
        gl.glDisable(0x0be2)
        gl.glEnable(0x0b71)
        gl.glBindTexture(0xde1,0)
        gl.glBindFramebuffer(0x8d40,fbo[0])
        shot=frame
        draw(frame)
        shot=undefined
        gl.glBindFramebuffer(0x8d40,0)
        gl.glBindTexture(0xde1,tex[0])
        gl.glDisable(0x0b71)
        gl.glUseProgram(screen)
        uniform(screen,'spec',[width,height,frame.time,frame.grain])
        uniform(screen,'look',frame.look)
        if(sample>0){
          gl.glEnable(0x0be2)
          gl.glBlendFunc(0x8003,0x8004)
          gl.glBlendColor(0,0,0,1/(sample+1))
        }
        gl.glDrawArrays(4,0,3)
      }
    },
    read(){
      gl.glReadPixels(0,0,width,height,0x1908,0x1401,rgba)
      const code=gl.glGetError()
      if(code)throw Error('GLES error 0x'+code.toString(16))
      return rgba
    },
    close(){egl.eglMakeCurrent(display,0n,0n,0n);egl.eglTerminate(display)}
  }
}

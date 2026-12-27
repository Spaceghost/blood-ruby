// Single-track, seekable VP8 WebM for the benchmark player. No audio,
// variable playback clock or server upload. Each program starts a cluster.
// https://www.webmproject.org/docs/container/ and RFC 9559 section 10.
const bytes = text => new TextEncoder().encode(text)
const scale = 1_000_000 // nanoseconds per WebM tick
const fps = 30
const timestamp = i => Math.round(i * 1_000_000 / fps) // WebCodecs uses microseconds

function uint(value, length = 1) {
  if (!Number.isSafeInteger(value) || value < 0 || value > 0xffffffff) throw Error('Invalid WebM size')
  while (value >= 256 ** length) length++
  const result = new Uint8Array(length)
  for (let i = length-1; i>=0; i--) {
    result[i] = value & 255
    value >>>= 8
  }
  return result
}

function float64(value) {
  const result = new Uint8Array(8)
  new DataView(result.buffer).setFloat64(0,value)
  return result
}

// EBML sizes lead with a width bit. The all-ones payload means unknown size.
function size(value) {
  for (let width=1; width<=4; width++) {
    const marker = 2 ** (7 * width)
    if (value < marker - 1) return uint(value+marker,width)
  }
  throw Error('Video exceeds the WebM size limit')
}

function element(id,...parts) {
  const length = parts.reduce((sum,p)=>sum+p.byteLength,0)
  const header = [uint(id),size(length)]
  const result = new Uint8Array(length+header[0].length+header[1].length)
  let offset = 0
  for (const part of [...header,...parts]) {
    result.set(part,offset)
    offset += part.length
  }
  return result
}

function webm(width,height,frames,clusters) {
  const header = element(0x1a45dfa3,
    element(0x4286,uint(1)),element(0x42f7,uint(1)),element(0x42f2,uint(4)),element(0x42f3,uint(8)),
    element(0x4282,bytes('webm')),element(0x4287,uint(2)),element(0x4285,uint(2)))
  const app = bytes('blood-ruby')
  const info = element(0x1549a966,element(0x2ad7b1,uint(scale)),element(0x4489,float64(frames*1000/fps)),
    element(0x4d80,app),element(0x5741,app))
  const tracks = element(0x1654ae6b,element(0xae,
    element(0xd7,uint(1)),element(0x73c5,uint(1)),element(0x83,uint(1)),element(0x9c,uint(0)),
    element(0x86,bytes('V_VP8')),element(0x23e383,uint(Math.round(1e9/fps))),
    element(0xe0,element(0xb0,uint(width)),element(0xba,uint(height)))))

  // Segment-relative offsets have fixed widths, so precomputing the index
  // sizes also works when the video grows beyond a one-byte address.
  const seek = offset => element(0x114d9b74,element(0x4dbb,
    element(0x53ab,uint(0x1c53bb6b)),element(0x53ac,uint(offset,4))))
  const cues = offset => element(0x1c53bb6b,...clusters.map(cluster=>{
    const cue = element(0xbb,element(0xb3,uint(cluster.time)),
      element(0xb7,element(0xf7,uint(1)),element(0xf1,uint(offset,4))))
    offset += cluster.payload.size
    return cue
  }))
  const cueOffset = seek(0).length + info.length + tracks.length
  const body = new Blob([seek(cueOffset),info,tracks,cues(cueOffset+cues(0).length),...clusters.map(c=>c.payload)])
  return new Blob([header,uint(0x18538067),size(body.size),body],{type:'video/webm'})
}

function configuration(canvas) {
  return {codec:'vp8', width:canvas.width, height:canvas.height, framerate:fps,
    bitrate:8_000_000, latencyMode:'quality'}
}

export async function supportsExport(canvas) {
  if (!globalThis.VideoEncoder || !globalThis.VideoFrame) return false
  try {
    return (await VideoEncoder.isConfigSupported(configuration(canvas))).supported
  } catch {
    return false
  }
}

// Draw exactly one frame for each timestamp, even if rendering is slower than
// playback. Keep at most a few frames queued and one cluster in JS memory.
export async function encodeFilm(canvas,seconds,sceneSeconds,draw,signal) {
  const clusters = []
  let blocks = [], start = 0, written = 0, fault
  const expected = Math.round(seconds*fps)
  const keyInterval = Math.round(sceneSeconds*fps)
  function flushCluster() {
    if (!blocks.length) return
    const payload = new Blob(blocks)
    clusters.push({time:start,payload:new Blob([uint(0x1f43b675),size(payload.size),payload])})
    blocks = []
  }
  function packet(chunk) {
    if (chunk.timestamp!==timestamp(written)) throw Error('Encoder skipped or reordered a frame')
    const time = Math.round(chunk.timestamp/1000)
    if (written%keyInterval===0) {
      if (chunk.type!=='key') throw Error('Missing keyframe')
      flushCluster()
      start = time
      blocks.push(element(0xe7,uint(start)))
    }
    const block = new Uint8Array(4+chunk.byteLength)
    block[0] = 0x81 // track 1
    new DataView(block.buffer).setInt16(1,time-start)
    block[3] = chunk.type==='key'?0x80:0
    chunk.copyTo(block.subarray(4))
    blocks.push(element(0xa3,block))
    written++
  }
  const encoder = new VideoEncoder({
    output(chunk) { try { packet(chunk) } catch (error) { fault=error } },
    error(error) { fault=error }
  })
  const nextTask = ()=>new Promise(resolve=>setTimeout(resolve,0))
  let sent = 0
  try {
    encoder.configure(configuration(canvas))
    while (sent<expected && !signal.aborted) {
      if (fault) throw fault
      if (encoder.encodeQueueSize>=4) {
        await nextTask()
        continue
      }
      draw(sent/fps)
      const frame = new VideoFrame(canvas,{timestamp:timestamp(sent),duration:timestamp(sent+1)-timestamp(sent)})
      try {
        encoder.encode(frame,{keyFrame:sent%keyInterval===0})
      } finally {
        frame.close()
      }
      sent++
      if (sent%2===0) await nextTask()
    }
    await encoder.flush()
    if (fault) throw fault
    if (!written || written!==sent) throw Error('Incomplete WebM')
    flushCluster()
    return webm(canvas.width,canvas.height,written,clusters)
  } finally {
    if (encoder.state!=='closed') encoder.close()
  }
}

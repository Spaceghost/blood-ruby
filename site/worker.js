// Both public paths share a single versioned static asset manifest.
const roots = ['/blood-ruby','/blood.rb']
const types = {
  ico:'image/x-icon', webmanifest:'application/manifest+json',
  wasm: 'application/wasm', webp: 'image/webp', mp4: 'video/mp4',
  gem: 'application/octet-stream', gz: 'application/gzip',
  txt: 'text/plain; charset=utf-8', js: 'text/javascript; charset=utf-8', vtt: 'text/vtt; charset=utf-8'
}
const policy = [
  "default-src 'none'", "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self'", "img-src 'self'", "font-src 'self'",
  "connect-src 'self'", "manifest-src 'self'", "media-src 'self'", "worker-src 'self'",
  "base-uri 'none'", "object-src 'none'", "frame-ancestors 'none'",
  "form-action 'none'"
].join('; ')

// The static asset binding can return the entire movie for a Range
// request. Stream the requested span without buffering a movie per viewer.
async function copySpan(body,destination,start,end) {
  const input=body.getReader(), output=destination.getWriter()
  let at=0
  try {
    while(at<=end) {
      const {value,done}=await input.read()
      if(done) throw Error('Short media body')
      const next=at+value.byteLength
      if(next>start) await output.write(value.subarray(Math.max(0,start-at),end-at+1))
      at=next
    }
    await output.close()
  } catch(error) {
    await output.abort(error).catch(()=>{})
  } finally {
    await input.cancel().catch(()=>{})
  }
}

// The binding can omit Content-Length on an otherwise fixed-size stream.
// Keep the pinned release length in sync with site/check-build.py.
const movieSizes={
  '/files/blood-ruby-activesupport-0.11.0.mp4':22328106,
  '/files/blood-ruby-0.10.0.mp4':21805383,
  '/files/blood-ruby-0.10.0-portrait.mp4':10401005,
  '/files/blood-ruby-0.2.0.mp4':22705488
}

function movie(request,response,path) {
  const {headers,body}=response
  const size=Number(headers.get('Content-Length') || movieSizes[path])
  const encoded=headers.get('Content-Encoding')
  if(!Number.isSafeInteger(size) || size<=0 || (encoded && encoded!=='identity'))return response
  headers.set('Accept-Ranges','bytes')
  const range=request.headers.get('Range')?.match(/^bytes=(\d*)-(\d*)$/i)
  const guard=request.headers.get('If-Range')
  if(!range || (!range[1] && !range[2]) || !body || (guard && guard!==headers.get('ETag')))return response
  const start=range[1]?Number(range[1]):Math.max(0,size-Number(range[2]))
  const end=range[1] && range[2]?Math.min(size-1,Number(range[2])):size-1
  headers.delete('Content-Length')
  if(start>end) {
    body.cancel().catch(()=>{})
    headers.set('Content-Range','bytes */'+size)
    return new Response(null,{status:416,headers})
  }
  headers.set('Content-Range',`bytes ${start}-${end}/${size}`)
  const {readable,writable}=new FixedLengthStream(end-start+1)
  void copySpan(body,writable,start,end)
  return new Response(readable,{status:206,headers})
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    const base = roots.find(p=>url.pathname===p || url.pathname.startsWith(p+'/'))
    // Cloudflare routes match the entire URL, including its query string.
    // Pass similarly named paths through to the domain's existing origin.
    if (!base) return fetch(request)
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return new Response(null, {status:405,headers:{Allow:'GET, HEAD'}})
    }
    const file = url.pathname.slice(base.length)
    url.pathname = !file || file==='/' ? '/index.html' : file
    if(file==='/activesupport' || file==='/activesupport/') url.pathname='/activesupport.html'
    const asset = await env.ASSETS.fetch(new Request(url, request))
    const response = new Response(asset.body, asset)
    const ext = url.pathname.split('.').at(-1)
    const headers = response.headers
    if (asset.ok) {
      if (types[ext]) headers.set('Content-Type', types[ext])
      if (file.endsWith('SHA256SUMS')) headers.set('Content-Type','text/plain; charset=utf-8')
      if (file.endsWith('.tar.gz') || ext==='gem') headers.set('Content-Disposition', 'attachment')
    }
    headers.set('Content-Security-Policy',policy)
    headers.set('X-Content-Type-Options','nosniff')
    headers.set('Referrer-Policy','strict-origin-when-cross-origin')
    headers.set('Permissions-Policy','camera=(), microphone=(), geolocation=()')
    headers.set('Cache-Control', ext==='ttf' ? 'public, max-age=604800' : 'public, max-age=0, must-revalidate, no-transform')
    return ext==='mp4' && response.status===200 ? movie(request,response,file) : response
  }
}

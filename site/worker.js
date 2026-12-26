// Both public paths share a single versioned static asset manifest.
const roots = ['/blood-ruby','/blood.rb']
const types = {
  ico:'image/x-icon', webmanifest:'application/manifest+json',
  wasm: 'application/wasm', webp: 'image/webp', mp4: 'video/mp4',
  gem: 'application/octet-stream', gz: 'application/gzip',
  js: 'text/javascript; charset=utf-8', vtt: 'text/vtt; charset=utf-8'
}
const policy = [
  "default-src 'none'", "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self'", "img-src 'self'", "font-src 'self'",
  "connect-src 'self'", "manifest-src 'self'", "media-src 'self'", "worker-src 'self'",
  "base-uri 'none'", "object-src 'none'", "frame-ancestors 'none'",
  "form-action 'none'"
].join('; ')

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
    return response
  }
}

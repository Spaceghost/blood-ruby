// Cloudflare Workers direct uploads. This command only replaces the named
// Worker and its asset manifest. Zone routes are managed separately.
import { readFile, readdir } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { extname } from 'node:path'

const name = 'blood-ruby-site'
const base = new URL('dist/',import.meta.url)
const account = process.env.CLOUDFLARE_ACCOUNT_ID
const token = process.env.CLOUDFLARE_API_TOKEN
const endpoint = '/workers/scripts/'+name
const mime = {
  '.html':'text/html; charset=utf-8', '.js':'text/javascript; charset=utf-8',
  '.css':'text/css; charset=utf-8', '.wasm':'application/wasm', '.svg':'image/svg+xml',
  '.ttf':'font/ttf', '.woff2':'font/woff2', '.webp':'image/webp', '.png':'image/png',
  '.ico':'image/x-icon', '.webmanifest':'application/manifest+json',
  '.rz':'application/octet-stream', '.8':'application/octet-stream',
  '.jpg':'image/jpeg', '.mp4':'video/mp4', '.json':'application/json',
  '.gem':'application/octet-stream', '.gz':'application/gzip', '.vtt':'text/vtt; charset=utf-8'
}

async function api(method, path, body, bearer = token) {
  const headers = {Authorization:'Bearer '+bearer}
  if (!(body instanceof FormData)) {
    headers['Content-Type'] = 'application/json'
    body = JSON.stringify(body)
  }
  const response = await fetch('https://api.cloudflare.com/client/v4/accounts/'+account+path,
                               {method,headers,body})
  const data = await response.json()
  if (!response.ok || !data.success) {
    throw new Error('Cloudflare '+response.status+' '+JSON.stringify(data.errors.map(e=>e.code)))
  }
  return data.result
}

async function files() {
  const manifest = {}, assets = new Map()
  for (const file of await readdir(base, {recursive:true,withFileTypes:true})) {
    if (file.isDirectory()) continue
    if (!file.isFile() || file.name.startsWith('.')) throw new Error('Unexpected file '+file.name)
    const path = file.parentPath+'/'+file.name
    const url = path.slice(base.pathname.length-1).replace(/^\/+/,'/')
    const data = await readFile(path)
    if (data.length>25*1024*1024) throw new Error('File exceeds 25 MiB '+url)
    const type = mime[extname(file.name)] || 'text/plain; charset=utf-8'
    const hash = createHash('sha256').update(type).update(data).digest('hex').slice(0,32)
    const key = url.startsWith('/') ? url : '/'+url
    manifest[key] = {hash,size:data.length}
    assets.set(hash,{data,type})
  }
  if (!manifest['/index.html']) throw new Error('Run site/build.sh first')
  return {manifest,assets}
}

async function upload({buckets,jwt},assets) {
  for (const bucket of buckets) {
    const form = new FormData()
    for (const hash of bucket) {
      const {data,type} = assets.get(hash)
      form.append(hash,new Blob([data.toString('base64')],{type}),hash)
    }
    const result = await api('POST','/workers/assets/upload?base64=true',form,jwt)
    if (result.jwt) return result.jwt
  }
  if (!buckets.length) return jwt
  throw new Error('Missing asset completion token')
}

const {manifest,assets} = await files()
const mode = process.argv[2]
if (mode==='--manifest') {
  console.log(JSON.stringify(manifest))
} else if (mode==='--upload-session') {
  // Used by an authenticated API client. Keep the session and stdout private.
  const chunks = []
  for await (const chunk of process.stdin) chunks.push(chunk)
  const session = JSON.parse(Buffer.concat(chunks).toString())
  console.log(await upload(session,assets))
} else {
  if (mode || !account || !token) throw new Error('Set CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN')
  const session = await api('POST',endpoint+'/assets-upload-session',{manifest})
  const jwt = await upload(session,assets)
  const form = new FormData()
  form.append('metadata',new Blob([JSON.stringify({
    main_module:'worker.js',compatibility_date:'2026-09-01',
    bindings:[{type:'assets',name:'ASSETS'}],
    assets:{jwt,config:{html_handling:'none',run_worker_first:true,not_found_handling:'none'}}
  })],{type:'application/json'}))
  const source = await readFile(new URL('worker.js',import.meta.url))
  form.append('worker.js',new Blob([source],{type:'application/javascript+module'}),'worker.js')
  const response = await api('PUT',endpoint,form)
  console.log(name, response.modified_on, Object.keys(manifest).length, 'assets')
}

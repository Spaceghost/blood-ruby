// Loopback preview using the same path routing, headers and video range
// handling as the deployed Worker. Serve the built tree only.
import {createServer} from 'node:http'
import {createReadStream} from 'node:fs'
import {realpath, stat} from 'node:fs/promises'
import {extname, sep} from 'node:path'
import {Readable} from 'node:stream'
import {pipeline} from 'node:stream/promises'
import worker from './worker.js'

const root = await realpath(new URL('./dist/',import.meta.url))
const headers = {
  '.js':'text/javascript', '.css':'text/css', '.html':'text/html; charset=utf-8',
  '.ttf':'font/ttf', '.svg':'image/svg+xml', '.png':'image/png', '.jpg':'image/jpeg',
  '.json':'application/json'
}

// The Worker writes a known byte count into this stream for partial video.
globalThis.FixedLengthStream = class extends TransformStream {
  constructor(bytes) {
    super({
      transform(chunk, stream) {
        bytes -= chunk.byteLength
        if (bytes < 0) throw Error('Long response')
        stream.enqueue(chunk)
      },
      flush() { if (bytes) throw Error('Short response') }
    })
  }
}

const env = {ASSETS:{async fetch(request) {
  const path = await realpath(root + new URL(request.url).pathname)
  const file = await stat(path)
  if (!path.startsWith(root + sep) || !file.isFile()) return new Response(null,{status:404})
  const body = request.method === 'HEAD' ? null : Readable.toWeb(createReadStream(path))
  return new Response(body,{headers:{
    'Content-Type':headers[extname(path)] || 'application/octet-stream',
    'Content-Length':String(file.size)
  }})
}}}

const port = Number(process.argv[2] || 38851)
const origin = 'http://127.0.0.1:' + port
createServer(async (req,res)=>{
  try {
    const url = new URL(req.url, origin)
    if (req.headers.host !== url.host || url.origin !== origin ||
        !/^\/(blood-ruby|blood\.rb)(\/|$)/.test(url.pathname)) {
      res.writeHead(404).end()
      return
    }
    if (!['GET','HEAD'].includes(req.method)) {
      res.writeHead(405, {Allow:'GET, HEAD'}).end()
      return
    }
    const response = await worker.fetch(new Request(url, {method:req.method,headers:req.headers}), env)
    res.writeHead(response.status, Object.fromEntries(response.headers))
    if (response.body) await pipeline(Readable.fromWeb(response.body),res)
    else res.end()
  } catch (error) {
    if (res.destroyed || res.headersSent) return res.destroy()
    if (error.code !== 'ENOENT') console.error(error.message)
    res.writeHead(error.code === 'ENOENT' ? 404 : 500).end()
  }
}).listen(port,'127.0.0.1',()=>console.log(origin+'/blood-ruby/'))

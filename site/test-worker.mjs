import { strict as assert } from 'node:assert'
import worker from './worker.js'

// Emulate the Workers fixed-length sink, including its byte limit.
globalThis.FixedLengthStream=class extends TransformStream {
  constructor(size){
    super({
      transform(chunk,ctl){
        size-=chunk.byteLength
        assert(size>=0)
        ctl.enqueue(chunk)
      },
      flush(){ assert.equal(size,0) }
    })
  }
}

const env={ASSETS:{fetch(request){
  assert.equal(new URL(request.url).pathname,'/demo.mp4')
  const stream=new ReadableStream({
    start(ctrl){
      for(const part of ['01','2345','6','789'])ctrl.enqueue(new TextEncoder().encode(part))
      ctrl.close()
    }
  })
  return new Response(stream,{headers:{'Content-Length':'10',ETag:'"movie"'}})
}}}

for(const root of ['blood.rb','blood-ruby']){
  for(const [range,status,expected,contentRange=null,ifRange] of [
    ['',200,'0123456789'],
    ['bytes=0-1',206,'01','bytes 0-1/10'],
    ['bytes=2-6',206,'23456','bytes 2-6/10'],
    ['bytes=7-',206,'789','bytes 7-9/10'],
    ['bytes=7-99',206,'789','bytes 7-9/10'],
    ['bytes=0-',206,'0123456789','bytes 0-9/10'],
    ['bytes=-3',206,'789','bytes 7-9/10'],
    ['bytes=-20',206,'0123456789','bytes 0-9/10'],
    ['bytes=10-',416,'','bytes */10'],
    ['bytes=-0',416,'','bytes */10'],
    ['bytes=7-2',416,'','bytes */10'],
    ['bytes=1-2,4-6',200,'0123456789'],
    ['bytes=-',200,'0123456789'],
    ['bytes=1-1',200,'0123456789',null,'"older"'],
    ['bytes=1-1',206,'1','bytes 1-1/10','"movie"']
  ]){
    const headers=new Headers({Range:range})
    if(ifRange)headers.set('If-Range',ifRange)
    const response=await worker.fetch(new Request('https://spacegho.st/'+root+'/demo.mp4',{headers}),env)
    assert.equal(response.status,status,range)
    assert.equal(response.headers.get('Content-Type'),'video/mp4')
    assert.equal(response.headers.get('Content-Range'),contentRange,range)
    assert.equal(response.headers.get('Accept-Ranges'),'bytes')
    assert.equal(await response.text(),expected,range)
  }
}
console.log('Checked single ranges, suffixes, If-Range, invalid offsets and full responses on both roots')
// Production Workers can know the asset length only after returning a
// response. The pinned file must support ranges in that case as well.
for (const [cut,size] of [['activesupport-0.11.0',22328106],['0.2.0',22705488],['0.10.0',21805383],['0.10.0-portrait',10401005]]) {
  const short=new Request('https://spacegho.st/blood.rb/files/blood-ruby-'+cut+'.mp4',{
    headers:{Range:'bytes=1-3'}
  })
  const noLength=await worker.fetch(short,{ASSETS:{fetch(){return new Response('hello')}}})
  assert.equal(noLength.status,206)
  assert.equal(noLength.headers.get('Content-Range'),'bytes 1-3/'+size)
  assert.equal(await noLength.text(),'ell')
}

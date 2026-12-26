// Verify the public response without running the site scripts. Crawlers only
// see the initial HTML, so a DOM test alone would miss broken preview tags.
import { strict as assert } from 'node:assert'
import { readFile } from 'node:fs/promises'

const canonical = 'https://spacegho.st/blood-ruby'
const alias = 'https://spacegho.st/blood.rb'
const cases = [
  ['Twitterbot/1.0','twitter:image','twitter.jpg'],
  ['facebookexternalhit/1.1','og:image','opengraph.jpg']
]
for (const [agent,field,image] of cases) {
  const headers = {'User-Agent':agent}
  for (const base of [canonical,alias]) {
    for (const suffix of ['', '/', '?ref=share']) {
      const page = await fetch(base+suffix,{headers})
      assert.equal(page.status,200)
      const html = await page.text()
      const tags = new Map([...html.matchAll(/<meta (?:property|name)="(.*?)" content="(.*?)">/g)]
        .map(([,k,v])=>[k,v]))
      assert.equal(tags.get('og:url'),canonical)
      assert.equal(tags.get('twitter:card'),'summary_large_image')
      assert.equal(tags.get('og:image:type'),'image/jpeg')
      assert.equal(tags.get('og:image:secure_url'),canonical+'/opengraph.jpg')
      assert.equal(tags.get('og:image:width'),'1774')
      assert.equal(tags.get('og:image:height'),'887')
      assert.equal(tags.get(field),canonical+'/'+image)
      assert.ok(tags.get(field+':alt'))
      assert.match(html,/rel="apple-touch-icon"/)
    }
  }
  const photo = await fetch(canonical+'/'+image,{headers})
  assert.equal(photo.status,200)
  assert.equal(photo.headers.get('content-type'),'image/jpeg')
  const file = Buffer.from(await photo.arrayBuffer())
  assert.equal(file.readUInt16BE(0),0xffd8)
  assert.ok(file.length < 5_000_000)
  assert.deepEqual(file,await readFile(new URL('./public/'+image,import.meta.url)))
  console.log(agent,image,file.length,'bytes')
}
for (const file of ['favicon.svg','favicon.ico','apple-touch-icon.png','icons/ruby-16.png',
                    'icons/ruby-32.png','icons/ruby-96.png','icons/ruby-192.png',
                    'icons/ruby-512.png','site.webmanifest']) {
  const res = await fetch(canonical+'/'+file)
  assert.equal(res.status,200)
  assert.match(res.headers.get('content-type'),/^(image\/|application\/manifest)/)
  assert.deepEqual(Buffer.from(await res.arrayBuffer()),await readFile(new URL('./public/'+file,import.meta.url)))
}
console.log('Icons, manifest and both sets of crawler metadata verified')

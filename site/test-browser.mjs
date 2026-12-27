import { chromium } from 'playwright-core'
import { strict as assert } from 'node:assert'
import { writeFile } from 'node:fs/promises'
const url = process.argv[2] || 'http://127.0.0.1:38851/blood-ruby/'
const browser = await chromium.launch({executablePath:process.env.CHROME, args:['--enable-unsafe-swiftshader']})
try {
  const page = await browser.newPage({viewport:{width:1560,height:940}, deviceScaleFactor:1.6, reducedMotion:'reduce'})
  page.setDefaultTimeout(30000)
  if (process.env.SLOW_WORKER) {
    await page.route('**/run.js', async route=>{
      await new Promise(resolve=>setTimeout(resolve,3250))
      await route.continue()
    },{times:1})
  }
  const failures = []
  page.on('pageerror', e=>failures.push(e.message))
  page.on('response', r=>{if (r.status()>=400) failures.push([r.status(),r.url()])})
  await page.goto(url)
  await page.waitForSelector('#crystal.ready')
  if (process.env.POSTER) {
    const data = await page.$eval('#crystal', c=>c.toDataURL('image/webp',.96))
    await writeFile(process.env.POSTER,Buffer.from(data.split(',')[1],'base64'))
  }
  const result = async (text='Exit 0')=>{
    await page.waitForFunction(()=>/^Exit |Compiled/.test(document.querySelector('#status').textContent))
    let status = await page.textContent('#status')
    let value = await page.textContent('#console')
    console.log(status,value.slice(0,75).trim())
    assert.equal(status,text)
    return value
  }
  await result()
  const cases = {cuts:'Brilliant  ◆  5.50 ct\n▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰',wire:'“Ruby”\nk1J1YnmU\nhttps://spacegho.st/blood-ruby?gem=%E2%80%9CRuby%E2%80%9D&lot=7',facets:'◆ RUBY',julia:'·:█████████▒▓▓▓▒█████████:·',patterns:'Shipment from Mogok\n◆ Reserve · 42 ct\n◇ Garnet · 7 ct\n◇ Ruby · 19 ct',packet:'16 bytes\n52554259002a8f6a3ff4000000000000\nUlVCWQAqj2o/9AAAAAAAAA==\nLot 2026 · RUBY × 42\n52.5 carats',gzip:'CRC32 4b4c9b1b\nVerified 1800 entries',closures:'7\n14\n21',inheritance:'a gemstone cut in Blood',primes:'[2, 3, 5, 7, 11',scanner:'◆ 3 bytes, 1 character\nRUBY × 42\nGARNET × 19\nSPINEL × 7\n68 stones',invoice:'Stones: $29.99\nTax: $2.47\nTotal: $32.46'}
  for (const [id, part] of Object.entries(cases)) {
    await page.click('[data-example="'+id+'"]')
    const output = await result()
    assert(output.includes(part))
    assert.equal(await page.locator('#console.julia').count(), id==='julia' ? 1 : 0)
    if (id==='julia') {
      assert.deepEqual(output.split('\n').slice(0,-1).map(row=>row.length), Array(25).fill(65))
      assert.equal(output.split('\n').length,26)
      for (const width of [320,390,748,1012,1560]) {
        await page.setViewportSize({width,height:940})
        assert(await page.locator('#console').evaluate(e=>e.scrollWidth<=e.clientWidth && e.scrollHeight<=e.clientHeight), 'Julia set fits at '+width)
      }
    }
    const preview = new URL(await page.getAttribute('#example-link','href'))
    assert.equal(preview.pathname,new URL(url).pathname)
    assert.equal(preview.search,'?example='+id)
    assert.equal(preview.hash,'#play')
  }
  await page.click('#dump')
  assert((await result('Compiled')).includes('Op.Call'))
  await page.fill('#code','p [Time.now.to_i, Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond), Process.respond_to?(:pid)]')
  await page.click('#run')
  assert.equal(await result(),'[0, 0, false]\n')
  await page.fill('#code','puts (1..100).sum')
  await page.press('#code','Control+Enter')
  assert.equal(await result(),'5050\n')
  await page.fill('#code','require "stringio"\nio=StringIO.new\nio.puts "garnet"\nio.rewind\nputs io.read')
  await page.click('#run')
  assert.equal(await result(),'garnet\n')
  await page.fill('#code','File.open("sample.rb","w") { |f| f.puts "gem" }\np Dir["*.rb"]\nputs File.read("sample.rb")')
  await page.click('#run')
  assert.equal(await result(),'["sample.rb"]\ngem\n')
  await page.fill('#code','puts (')
  await page.click('#run')
  assert((await result('Exit 1')).includes('SyntaxError'))
  await page.fill('#code','while true; end')
  await page.click('#run')
  assert((await result('Exit 1')).includes('Stopped'))
  await page.click('#reset')
  await result()
  await page.click('[data-example="gzip"]')
  await page.fill('#code','puts "draft"')
  const original = new URL(await page.getAttribute('#example-link','href'))
  assert.equal(original.search,'?example=gzip')
  await page.goto(original.href)
  assert((await result()).includes(cases.gzip))
  assert.equal(await page.getAttribute('[data-example="gzip"]','aria-pressed'),'true')
  original.searchParams.set('example','constructor')
  await page.goto(original.href)
  assert((await result()).includes(cases.facets))
  await page.click('[data-metric="compat"]')
  assert.match(await page.textContent('#runtimes'),/680 \/ 680/)
  await page.selectOption('#sample','method')
  for (const metric of ['batch','single','rss']) {
    await page.click('[data-metric="'+metric+'"]')
    assert.equal(await page.locator('#sample option').count(),10)
    await page.selectOption('#sample','fibonacci')
    assert.equal(await page.locator('#runtimes progress').count(),4)
    assert.match(await page.getAttribute('#program','href'),/fibonacci\.rb$/)
    assert.match(await page.textContent('#units'),metric==='rss' ? /MiB/ : /ms/)
  }
  const specs = await page.evaluate(async () => (await fetch('/blood-ruby/results/rubyspec.json')).json())
  const formatted = n=>n.toLocaleString('en-US')
  const expectSpecs = async data=>{
    assert.equal(await page.textContent('#spec-matches'),formatted(data.shared))
    const cells = await page.locator('#spec-stats td').allTextContents()
    assert.deepEqual(cells,['pass','fail','error','skip','incomplete'].flatMap(key=>
      ['blood-ruby','ruby'].map(engine=>formatted(data[engine][key]))))
    assert(!/undefined|NaN/.test(await page.innerText('#rubyspec')))
  }
  await page.waitForSelector('#spec-map')
  await expectSpecs(specs.summary)
  const base = await page.evaluate(async () => (await fetch('/blood-ruby/spec-base.json')).json())
  assert.equal(base.files_sha256,specs.files_sha256)
  assert.deepEqual(base.harness,specs.harness)
  assert((await page.getAttribute('#spec-base','href')).endsWith('/v'+specs.versions['blood-ruby'].runtime+'/results/rubyspec-v'+base.version+'.md'))
  const history = base.changes
  assert.equal(history.binary_sha256,specs.binary_sha256)
  assert.equal(await page.textContent('#spec-history'),formatted(history.new_passes)+' newly counted passes · '+
    formatted(history.lost_passes)+' lost passes · '+
    formatted(history.more_expectations+history.fewer_expectations)+' passes with changed expectation counts')
  const delta = specs.summary.shared-base.matches.reduce((sum,x)=>sum+(x??0),0)
  assert((await page.textContent('#spec-delta')).includes(formatted(delta)+' matching passes'))
  const rows = Object.values(specs.files)
  for (const [option,qualifies] of Object.entries({
    gain:(row,n)=>row.shared > (n??0),
    loss:(row,n)=>row.shared < (n??0),
    finished:(row,n)=>n===null && row['blood-ruby'][0]==='complete',
    unfinished:(row,n)=>n!==null && row['blood-ruby'][0]!=='complete'
  })) {
    const chosen = rows.filter((row,i)=>qualifies(row,base.matches[i]))
    await page.selectOption('#spec-change',option)
    assert.equal(await page.textContent('#spec-matches'),formatted(chosen.reduce((n,r)=>n+r.shared,0)))
    assert.equal(await page.isVisible('#spec-empty'),chosen.length===0)
    if (chosen.length) {
      assert.equal(await page.getAttribute('#spec-map','aria-valuemax'),String(chosen.length))
      assert((await page.textContent('#spec-detail')).includes('v'+base.version))
    }
  }
  await page.selectOption('#spec-change','all')
  await expectSpecs(specs.summary)
  for(const suite of ['language','library','command_line','core']) {
    await page.click('[data-suite="'+suite+'"]')
    await expectSpecs(specs.groups[suite])
  }
  await page.fill('#spec-search','pack')
  const packed = Object.entries(specs.files).filter(([path])=>path.startsWith('core/') && path.includes('pack'))
  assert.equal(await page.getAttribute('#spec-map','aria-valuemax'),String(packed.length))
  assert.equal(await page.textContent('#spec-matches'),formatted(packed.reduce((sum,[,r])=>sum+r.shared,0)))
  await page.selectOption('#spec-change','gain')
  await page.click('[data-outcome=clean]')
  const packLink = new URL(await page.getAttribute('#spec-view','href'))
  assert.equal(packLink.search,'?suite=core&find=pack&change=gain&outcome=clean')
  const packMatches = await page.textContent('#spec-matches')
  await page.selectOption('#spec-change','all')
  await page.fill('#spec-search','core/string/')
  await expectSpecs(specs.groups['core/string'])
  await page.fill('#spec-search','core/array/comparison_spec.rb')
  assert.equal(await page.getAttribute('#spec-map','aria-valuemax'),'1')
  assert.equal(await page.textContent('#spec-matches'),'10')
  assert.equal(await page.getAttribute('#spec-file','href'),
    'https://github.com/ruby/spec/blob/'+specs.sources.spec.commit+'/core/array/comparison_spec.rb')
  const specLink = new URL(await page.getAttribute('#spec-link','href'))
  assert.equal(specLink.searchParams.get('spec'),'core/array/comparison_spec.rb')
  assert.equal(specLink.hash,'#rubyspec')
  await page.click('[data-outcome=partial]')
  assert(await page.isVisible('#spec-empty'))
  await page.click('#spec-clear')
  await expectSpecs(specs.summary)
  await page.click('[data-outcome=partial]')
  assert.equal(await page.textContent('#spec-matches'),'0')
  assert.equal(await page.getAttribute('#spec-map','aria-valuemax'),String(specs.summary['blood-ruby'].incomplete))
  await page.click('[data-outcome=all]')
  await page.press('#spec-map','End')
  assert(await page.locator('#spec-next').isDisabled())
  assert.equal(await page.getAttribute('#spec-map','aria-valuenow'),String(Object.keys(specs.files).length))
  await page.press('#spec-map','Home')
  assert(await page.locator('#spec-prev').isDisabled())
  await page.click('#spec-next')
  assert.equal(await page.getAttribute('#spec-map','aria-valuenow'),'2')
  await page.press('#spec-map','ArrowDown')
  assert(Number(await page.getAttribute('#spec-map','aria-valuenow'))>2)
  await page.click('#spec-map')
  const chosen = Number(await page.getAttribute('#spec-map','aria-valuenow'))
  assert(chosen>1000 && chosen<3000)
  assert.equal(await page.textContent('#spec-file'),Object.keys(specs.files)[chosen-1]+'\u00a0↗')
  console.log('RubySpec totals, core/string, source links, filtering and keyboard navigation passed')
  await page.waitForSelector('.assay-plot')
  await page.waitForSelector('#load-summary:not(:empty)')
  const components = await page.evaluate(async () => (await fetch('/blood-ruby/results/components.json')).json())
  assert.deepEqual(Object.keys(components).sort(), ['jruby','ruby','truffleruby'])
  for (const [host, run] of Object.entries(components)) {
    await page.click('[data-host="'+host+'"]')
    const methods = ['issue_card',...Object.keys(run.summary).filter(n=>n!=='issue_card' && run.summary[n].enabled)]
    const indirect = ['classify','tableize']
    for (const method of ['truncate_words','truncate_bytes']) {
      if (run.enabled.includes(method)) indirect.push(...Object.keys(run.summary).filter(key=>key.startsWith(method+'_')))
    }
    if (run.enabled.includes('transliterate')) indirect.push('transliterate_ascii','transliterate_decomposed','transliterate_long')
    if (run.enabled.includes('transliterate') || run.enabled.includes('parameterize')) indirect.push('parameterize_unicode','parameterize_long')
    if (run.enabled.includes('to_query')) indirect.push('to_query_flat','to_query_namespace')
    if (run.enabled.includes('truncate')) indirect.push('truncate_separator','truncate_unicode')
    if (run.enabled.includes('xml_name_escape')) indirect.push('xml_name_escape_unicode')
    if (run.enabled.includes('tidy_bytes')) indirect.push('tidy_bytes_unicode','tidy_bytes_repair','tidy_bytes_force')
    if (run.enabled.includes('blank?')) indirect.push('present?','presence')
    if (run.enabled.includes('unwrapped_html_escape')) indirect.push('html_escape')
    assert.deepEqual(new Set(methods),new Set(['issue_card',...indirect,...run.enabled]))
    assert.deepEqual(await page.locator('#assay-op option').evaluateAll(opts=>opts.map(o=>o.value)),methods)
    for (const name of methods) {
      await page.selectOption('#assay-op',name)
      assert.equal(await page.textContent('#assay-ratio'),run.summary[name].speedup.toFixed(2)+'×')
      assert.equal(await page.locator('#assay-traces .mark').count(),run.pairs*2)
      assert(!/NaN|undefined/.test(await page.innerText('#activesupport')))
      const link = new URL(await page.getAttribute('#assay-share','href'))
      assert.equal(link.searchParams.get('engine'),host)
      assert.equal(link.searchParams.get('workload'),name)
      assert.equal(link.hash,'#activesupport')
      assert.equal((await page.textContent('#assay-method')).includes('Allocations'),host==='ruby')
      assert.equal(await page.locator('#assay-max').evaluate(e=>getComputedStyle(e).textTransform),'none')
    }
    await page.selectOption('#assay-op','truncate_bytes')
    for (const width of [320,390,700,800,960,1440]) {
      await page.setViewportSize({width,height:860})
      const ratio = await page.locator('#assay-ratio').boundingBox()
      const panel = await page.locator('.assay-lead').boundingBox()
      assert(ratio.x + ratio.width <= panel.x + panel.width + 1,'ActiveSupport ratio width '+width)
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,'ActiveSupport overflow '+width)
    }
  }
  assert.match(await page.textContent('#assay-source'), /blood-ruby-activesupport/)
  assert.equal(await page.textContent('#blood-rails-install'),'gem "blood-rails"')
  assert.equal(await page.locator('#gems .package').count(),6)
  assert.deepEqual(await page.evaluate(async () => {
    const ids = Array.from(document.querySelectorAll('[id]'),item=>item.id)
    const broken = ids.filter((id,i)=>ids.indexOf(id)!==i)
    let copied
    Object.defineProperty(navigator,'clipboard',{configurable:true,value:{writeText:async text=>{copied=text}}})
    for(const button of document.querySelectorAll('[data-copy]')){
      const field = document.getElementById(button.dataset.copy)
      copied = undefined
      button.click()
      await Promise.resolve()
      if(button.hidden || !field || copied!==field.textContent+'\n') broken.push(button.dataset.copy)
    }
    return broken
  }),[],'Unique targets and install commands for every copy button')
  await page.waitForSelector('.rail-sheet')
  const progress = await page.evaluate(async () => (await fetch('/blood-ruby/results/redmine.json')).json())
  assert.equal(progress.sha256, await page.evaluate(async () =>
    (await (await fetch('/blood-ruby/results/single.json')).json()).executables_sha256['blood-ruby']))
  assert((await page.textContent('#adapter-summary')).includes(progress.tests.adapter.tests.toLocaleString('en-US')))
  const detail = await page.textContent('#load-summary')
  assert(detail.includes(formatted(progress.locales.values)))
  assert(detail.includes('BigDecimal '+progress.decimal.version))
  assert(detail.includes('opt-in concurrent map adapter'))
  assert(progress.load.gzip.match && detail.includes('gzip round trip passed'))
  assert(progress.load.concurrent_map.match)
  assert(progress.load.rouge.match && detail.includes('Ruby highlighting with Rouge passed'))
  assert((await page.textContent('#parser-summary')).includes('Installed gems'))
  assert.equal(await page.textContent('#rail-figure'), progress.summary.replay.underscore.speedup.toFixed(2)+'×')
  for (const metric of ['pages','fresh','warm','replay']) {
    await page.setViewportSize({width:1180,height:820})
    await page.click('[data-rails="'+metric+'"]')
    const expectedRows = metric==='pages' ? 7 : Object.keys(progress.summary[metric==='replay'?'replay':'direct']).length
    assert.equal(await page.locator('#rail-values tr').count(),expectedRows)
    assert.equal(await page.locator('#rail-values progress').count(),2*expectedRows)
    assert.equal(await page.getAttribute('[data-rails="'+metric+'"]','aria-pressed'),'true')
    assert(!/NaN|undefined/.test(await page.innerText('#rails')))
    assert.equal(await page.isVisible('#rail-configs'),metric==='pages')
    if (metric==='pages') {
      const {requests} = progress.summary
      assert.equal(await page.textContent('#rail-stock-time'),requests.stock.six_pages_ms.toFixed(2)+' ms')
      for (const key of ['yaml','text','adapter']) {
        const button = page.locator('[data-config="'+key+'"]')
        await button.click()
        const ms = requests[key].six_pages_ms
        const delta = (ms/requests.stock.six_pages_ms-1)*100
        assert.equal(await button.getAttribute('aria-pressed'),'true')
        assert.equal(await button.locator('span').textContent(),ms.toFixed(2)+' ms')
        assert.equal(await page.textContent('#rail-figure'),(delta>0?'+':'')+delta.toFixed(1)+'%')
        assert.equal(await page.textContent('#rail-values tr:last-child td:last-child'),ms.toFixed(2))
        const note = await page.textContent('#rail-note')
        assert(note.includes('to '+requests[key].yaml.stringio_requires+'.'))
        assert(note.includes(requests[key].process_medians_ms.length*7+' requests per route'))
        for (const {six_pages_ms: times} of progress.request_cycles || []) {
          const delta = (times[key]/times.stock-1)*100
          assert((await page.textContent('#rail-caption')).includes(delta.toFixed(1)+'%'))
        }
        for (const width of [320,720,1440]) {
          await page.setViewportSize({width,height:800})
          assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,key+' overflow at '+width)
        }
      }
    }
    const vmMode = metric==='fresh' || metric==='warm'
    assert.equal(await page.isVisible('#rail-direct'),vmMode)
    if (vmMode) {
      const key = metric==='fresh'?'process_ms':'call_us'
      for (const type of ['adapter','stock']) {
        await page.click('[data-direct="'+type+'"]')
        const engine = type==='adapter'?'blood-ruby+adapter':'blood-ruby'
        const measured = Object.values(progress.summary.direct).filter(r=>r[engine])
        const focus = progress.summary.direct[type==='adapter'?'inflector':'diff']
        assert.equal(await page.textContent('#rail-figure'),(focus[engine][key]/focus.ruby[key]).toFixed(2)+'×')
        assert.deepEqual(await page.locator('#rail-values tr').evaluateAll(rs=>rs.map(r=>
          [...r.querySelectorAll('td')].map(td=>td.textContent))),
          measured.map(r=>[r.ruby[key].toFixed(3), r[engine][key].toFixed(3), (r[engine][key]/r.ruby[key]).toFixed(2)+'×']))
        assert((await page.textContent('#rail-caption')).includes(focus[engine][key].toFixed(3)))
        await page.setViewportSize({width:320,height:760})
        assert(await page.locator('#rail-values td').evaluateAll(cells=>cells.every(td=>td.scrollWidth<=td.clientWidth+1)))
      }
    }
    for (const width of [320,375,720,940,1440]) {
      await page.setViewportSize({width,height:800})
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,metric+' overflow at '+width)
    }
  }
  for (const width of [320,375,430,720,800,950,1024,1440]) {
    await page.setViewportSize({width,height:800})
    const content = await page.evaluate(()=>document.documentElement.scrollWidth)
    assert.equal(content,width,'overflow at '+width)
  }
  if (!process.env.POSTER) assert.deepEqual(failures,[])
  await page.goto(packLink.href)
  await page.waitForSelector('.spec-report:not([hidden])')
  assert.equal(await page.textContent('#spec-matches'),packMatches)
  assert.equal(await page.inputValue('#spec-search'),'pack')
  assert.equal(await page.inputValue('#spec-change'),'gain')
  assert.equal(await page.getAttribute('[data-outcome=clean]','aria-pressed'),'true')
  assert.equal(await page.getAttribute('[data-suite=core]','aria-pressed'),'true')
  await page.goto(specLink.href)
  await page.waitForSelector('#spec-map')
  assert.equal(await page.getAttribute('#spec-map','aria-valuemax'),'1')
  assert.equal(await page.textContent('#spec-matches'),'10')
  assert.equal(await page.inputValue('#spec-search'),'core/array/comparison_spec.rb')
  const exampleRows = page.locator('#case-rows tr')
  assert.equal(await exampleRows.count(),0)
  await page.click('#spec-examples summary')
  await page.waitForSelector('#case-scroll')
  assert.equal(await exampleRows.count(),10)
  await page.selectOption('#case-filter','unmatched')
  await page.waitForFunction(()=>document.querySelector('#case-status').textContent==='0 of 10 examples')
  assert.equal(await exampleRows.count(),0)
  const path = 'language/lambda_spec.rb'
  await page.fill('#spec-search',path)
  await page.selectOption('#case-filter','error')
  const errors = specs.files[path]['blood-ruby'][specs.file_columns.indexOf('error')]
  await page.waitForFunction(n=>document.querySelector('#case-status').textContent.startsWith(n+' of '),errors)
  assert.equal(await page.locator('#case-rows td:nth-child(2)[data-verdict=error]').count(),errors)
  await page.selectOption('#case-filter','matched')
  await page.waitForFunction(n=>document.querySelectorAll('#case-rows tr').length===n,specs.files[path].shared)
  const exampleLink = new URL(await page.getAttribute('#spec-link','href'))
  assert.equal(exampleLink.searchParams.get('examples'),'matched')
  await page.goto(exampleLink.href)
  await page.waitForSelector('#case-scroll')
  assert.equal(await page.inputValue('#case-filter'),'matched')
  assert.equal(await exampleRows.count(),specs.files[path].shared)
  await page.setViewportSize({width:320,height:820})
  assert(await page.locator('#case-scroll').evaluate(e=>e.scrollWidth<=e.clientWidth))
  const changesUrl = new URL('?change=new#rubyspec',url)
  await page.goto(changesUrl.href)
  await page.waitForSelector('#case-rows small')
  assert.equal(await page.inputValue('#spec-change'),'new')
  assert.equal(await page.inputValue('#case-filter'),'new')
  const added = Object.values(history.files).filter(([notes])=>notes.some(([,v,n])=>v!=='pass'||n===0))
  assert.equal(await page.getAttribute('#spec-map','aria-valuemax'),String(added.length))
  assert.equal(new URL(await page.getAttribute('#spec-view','href')).searchParams.get('change'),'new')
  await page.selectOption('#spec-change','checks')
  await page.waitForSelector('#case-rows small')
  assert.equal(await page.inputValue('#case-filter'),'checks')
  assert(await page.isVisible('#spec-clear'))
  await page.click('#spec-clear')
  assert(await page.isHidden('#spec-clear'))
  assert.equal(await page.inputValue('#case-filter'),'all')
  for (const [file,key,count,previous] of [
    ['core/numeric/step_spec.rb','new',208,'file incomplete'],
    ['core/encoding/find_spec.rb','checks',2,'pass · 70']
  ]) {
    const target = new URL('?spec='+file+'&examples='+key+'#rubyspec',url)
    await page.goto(target.href)
    await page.waitForSelector('#case-rows small')
    assert.equal(await page.inputValue('#case-filter'),key)
    assert.equal(await exampleRows.count(),count)
    const labels = await page.locator('#case-rows small').allTextContents()
    assert.equal(labels.length,count)
    assert(labels.every(s=>s==='v'+base.version+' · '+previous))
    assert.equal(new URL(await page.getAttribute('#spec-link','href')).searchParams.get('examples'),key)
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320)
  }
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320)
  await page.setViewportSize({width:1440,height:820})
  await page.addInitScript(()=>{
    const get = HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext = function(kind,...args) {
      return kind==='webgl2' ? null : get.call(this,kind,...args)
    }
  })
  await page.click('[data-host="truffleruby"]')
  await page.selectOption('#assay-op','truncate_bytes')
  await page.goto(await page.getAttribute('#assay-share','href'))
  await page.waitForSelector('.assay-plot')
  await page.waitForSelector('#load-summary:not(:empty)')
  assert.equal(await page.inputValue('#assay-op'),'truncate_bytes')
  assert.equal(await page.getAttribute('[data-host="truffleruby"]','aria-pressed'),'true')
  await page.waitForSelector('#crystal.ready')
  const canvas = page.locator('#crystal')
  const first = await canvas.evaluate(c=>c.toDataURL())
  assert(first.length>20000)
  await canvas.press('ArrowRight')
  await page.waitForFunction(prev=>document.querySelector('#crystal').toDataURL()!==prev,first)
  const still = await canvas.evaluate(c=>c.toDataURL())
  await page.click('.motion')
  await page.waitForFunction(prev=>document.querySelector('#crystal').toDataURL()!==prev,still)
  await page.click('.motion')
  assert.equal(await page.getAttribute('.motion','aria-label'),'Play animation')
  assert.deepEqual(failures,[])
  console.log('Playground and layout checks passed')
} finally {
  await browser.close()
}

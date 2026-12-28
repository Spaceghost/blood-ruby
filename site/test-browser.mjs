import { chromium } from 'playwright-core'
import { strict as assert } from 'node:assert'
import { writeFile } from 'node:fs/promises'
import { createHash } from 'node:crypto'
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
  const optics = await page.evaluate(async () => {
    const {createScene, pose, rotation, cycleSeconds} = await import('/blood-ruby/optics.js')
    const {drawCut} = await import('/blood-ruby/cut.js')
    const surface = () => Object.assign(document.createElement('canvas'), {width:256, height:256})
    const main = surface()
    const cut = surface()
    const gl = main.getContext('webgl2', {preserveDrawingBuffer:true, antialias:false})
    const draw = createScene(gl)
    const fallback = drawCut(cut)
    function loop(canvas, render) {
      render(pose(0))
      const start = canvas.toDataURL()
      render(pose(1))
      const moves = start !== canvas.toDataURL()
      render(pose(cycleSeconds))
      return moves && start === canvas.toDataURL()
    }
    // Isolate the culet. A rotating facet should never hide a one-frame
    // discontinuity where liquid detaches or starts growing again.
    const view = pose(0)
    const m = rotation(view.tilt, view.azimuth, view.lean)
    const scale = 4.85 / (4.85 + 1.039*m[5])
    view.lens = [.28, .28, -1.039*m[3]*scale, (view.height - 1.039*m[4])*scale - .19]
    function tip(time) {
      draw({...view,time})
      const pixels = new Uint8Array(256*256*4)
      gl.readPixels(0,0,256,256,gl.RGBA,gl.UNSIGNED_BYTE,pixels)
      return pixels
    }
    function diff(a,b) {
      const left = tip(a), right = tip(b)
      return left.reduce((n,x,i)=>n + (Math.abs(x-right[i])>16 ? 1 : 0), 0)
    }
    const jump = t => diff(t - .00001, t + .00001)
    return {webgl:loop(main,draw), canvas:loop(cut,fallback), movement:diff(.3,.78),
      release:jump(.5), reset:jump(1.56), cycle:diff(cycleSeconds - .00001,.00001)}
  })
  assert(optics.webgl && optics.canvas && optics.movement>1000, JSON.stringify(optics))
  assert(Math.max(optics.release,optics.reset,optics.cycle)<100, JSON.stringify(optics))
  console.log('Moving ruby and droplet continuity', optics)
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
  const cases = {cuts:'Brilliant  ◆  5.50 ct\n▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰',wire:'“Ruby”\nk1J1YnmU\nhttps://spacegho.st/blood-ruby?gem=%E2%80%9CRuby%E2%80%9D&lot=7',facets:'◆ RUBY',pairs:'◆ Rose   2 × 2 ct  $320\n◆ Oval   2 × 2 ct  $380',julia:'·:█████████▒▓▓▓▒█████████:·',patterns:'Shipment from Mogok\n◆ Reserve · 42 ct\n◇ Garnet · 7 ct\n◇ Ruby · 19 ct',packet:'16 bytes\n52554259002a8f6a3ff4000000000000\nUlVCWQAqj2o/9AAAAAAAAA==\nLot 2026 · RUBY × 42\n52.5 carats',gzip:'CRC32 4b4c9b1b\nVerified 1800 entries',closures:'7\n14\n21',inheritance:'a gemstone cut in Blood',primes:'[2, 3, 5, 7, 11',scanner:'◆ 3 bytes, 1 character\nRUBY × 42\nGARNET × 19\nSPINEL × 7\n68 stones',invoice:'Stones: $29.99\nTax: $2.47\nTotal: $32.46'}
  for (const [id, part] of Object.entries(cases)) {
    await page.click('[data-example="'+id+'"]')
    const output = await result()
    assert(output.includes(part))
    assert.equal(await page.locator('#console.julia').count(), id==='julia' ? 1 : 0)
    if (id==='julia') {
      assert.deepEqual(output.split('\n').slice(0,-1).map(row=>row.length), Array(25).fill(65))
      assert.equal(output.split('\n').length,26)
      assert.equal(createHash('sha256').update(output).digest('hex'),
        '05f4ce97953db2ab3c8bb7816cc379e505e9f4f135ce068f23f4ecc368e66603')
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
  assert.equal(await page.isVisible('#release-delta'),false)
  assert.equal(await page.isVisible('#paired-runs'),false)
  assert.equal(await page.isVisible('#time-source'),false)
  await page.selectOption('#sample','method')
  for (const metric of ['batch','single','rss']) {
    await page.click('[data-metric="'+metric+'"]')
    assert.equal(await page.locator('#sample option').count(),10)
    await page.selectOption('#sample','fibonacci')
    assert.equal(await page.locator('#runtimes progress').count(),4)
    assert.match(await page.getAttribute('#program','href'),/fibonacci\.rb$/)
    assert.match(await page.textContent('#units'),metric==='rss' ? /MiB/ : /ms/)
    assert.equal(await page.locator('#delta-series button').count(),10)
    const runData = await page.evaluate(async key => (await fetch('/blood-ruby/results/'+key+'.json')).json(),
      metric==='batch'?'batch':'single')
    const midpoint = list => {
      const values = [...list].sort((a,b)=>a-b)
      return (values[Math.floor((values.length-1)/2)] + values[Math.floor(values.length/2)]) / 2
    }
    assert.equal(await page.isVisible('#time-source'),metric!=='rss')
    for (const field of metric==='rss'?['peak_kib']:['cpu_ms','wall_ms']) {
      if (metric!=='rss') await page.click('[data-time-source="'+field+'"]')
      await page.click('[data-delta="floats"]')
      assert.equal(await page.inputValue('#sample'),'floats')
      assert((await page.textContent('#delta-task')).includes('Mandelbrot'))
      const change = k => {
        const old = midpoint(runData.previous.samples[k][field])
        const current = midpoint(runData.samples[k]['blood-ruby'][field])
        const pct = 100*(current/old-1)
        return Math.abs(pct)<0.05?'0.0%':(pct>0?'+':'')+pct.toFixed(1)+'%'
      }
      assert.equal(await page.textContent('#delta-figure'),change('floats'))
      assert.deepEqual(await page.locator('#delta-series button span:last-child').allTextContents(),
        Object.keys(runData.samples).map(change))
      const chart = new URL(await page.getAttribute('#comparison-share','href'))
      assert.equal(chart.hash,'#compare')
      assert.equal(chart.searchParams.get('metric'),metric)
      assert.equal(chart.searchParams.get('program'),'floats')
      assert.equal(new URL(await page.getAttribute('#benchmark-film','href')).search,chart.search)
      const pairedFilm = new URL(await page.getAttribute('#release-film','href'))
      assert.equal(pairedFilm.searchParams.get('compare'),'releases')
      pairedFilm.searchParams.delete('compare')
      assert.equal(pairedFilm.search,chart.search)
      assert.equal(chart.searchParams.get('clock'),field==='cpu_ms'?'cpu':null)
      const divisor = metric==='rss'?1024:runData.repeat
      const earlier = runData.previous.samples.floats[field]
      const latest = runData.samples.floats['blood-ruby'][field]
      const fewer = latest.filter((v,i)=>v<earlier[i]).length
      assert((await page.textContent('#pair-count')).endsWith('in '+fewer+' of '+earlier.length+' pairs'))
      assert.equal(await page.locator('#pair-marks i').count(),earlier.length)
      assert.equal(await page.locator('#pair-marks .less').count(),fewer)
      assert.match(runData.previous.order, /current first in measured round 1/)
      await page.click('#paired-runs summary')
      assert(await page.isVisible('#pair-rows'))
      const firstVersion = runData.versions['blood-ruby'].split(' ')[1]
      const oldVersion = runData.previous.version.split(' ')[1]
      assert.deepEqual(await page.locator('#pair-rows td:first-of-type').allTextContents(),
        latest.map((_,i)=>i%2 ? oldVersion : firstVersion))
      for (const [i,values] of [earlier,latest].entries()) {
        assert.deepEqual(await page.locator('#pair-rows td:nth-of-type('+(i+2)+')').allTextContents(),
          values.map(n=>(n/divisor).toFixed(metric==='rss'?2:3)))
      }
      await page.click('#paired-runs summary')
      assert.deepEqual(await page.locator('#runtimes>div>span:last-child').allTextContents(),
        Object.values(runData.samples.floats).map(row=>(midpoint(row[field])/divisor).toFixed(metric==='rss'?2:3)))
    }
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
  const countPasses = (n,label)=>formatted(n)+' '+label+(n===1?' pass':' passes')
  const changedChecks = history.more_expectations+history.fewer_expectations
  assert.equal(await page.textContent('#spec-history'),countPasses(history.new_passes,'new')+' · '+
    countPasses(history.lost_passes,'lost')+' · '+formatted(changedChecks)+' passing '+
    (changedChecks===1?'example':'examples')+' ran a different number of checks')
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
  await page.waitForSelector('#load-summary:not(:empty)',{state:'attached'})
  const components = await page.evaluate(async () => (await fetch('/blood-ruby/results/components.json')).json())
  assert.deepEqual(Object.keys(components).sort(), ['jruby','ruby','truffleruby'])
  const adapterHistory = await page.evaluate(async () => (await fetch('/blood-ruby/results/adapters-v0.13.0.json')).json())
  const changeText = (stock, enabled) => (enabled < stock ? '−' : '+') +
    Math.abs((enabled / stock - 1) * 100).toFixed(1) + '%'
  async function checkHistory(id, old, current) {
    const panel = page.locator('#'+id)
    assert.equal(await panel.isVisible(), Boolean(old))
    if (!old) return
    const summary = panel.locator('summary')
    if (!await panel.evaluate(p => p.open)) await summary.click()
    const changes = [old, current].map(pair => changeText(...pair))
    assert.deepEqual(await panel.locator('tbody td:last-child').allTextContents(), changes)
    for (const value of changes) assert((await summary.textContent()).includes(value))
    assert((await panel.locator('a').getAttribute('href')).includes('/v0.13.0/results/'))
  }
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
    // tag_options has its own Action View replay. The I18n hook is
    // exercised by interpolating three different Redmine messages.
    if (run.enabled.includes('interpolate_hash')) indirect.push('interpolate','interpolate_notice','interpolate_long')
    const singleMethods = run.enabled.filter(name=>!['tag_options','interpolate_hash'].includes(name))
    assert.deepEqual(new Set(methods),new Set(['issue_card',...indirect,...singleMethods]))
    assert.deepEqual(await page.locator('#assay-op option').evaluateAll(opts=>opts.map(o=>o.value)),methods)
    assert.equal(await page.locator('#assay-op option').first().textContent(), 'Issue card · 5 calls')
    assert.equal(await page.locator('#assay-op option').evaluateAll(opts => new Set(opts.map(o => o.textContent)).size), methods.length)
    for (const name of methods) {
      await page.selectOption('#assay-op',name)
      assert.equal(await page.locator('#issue-calls').isVisible(),name==='issue_card')
      assert.equal(await page.textContent('#assay-ratio'),run.summary[name].speedup.toFixed(2)+'×')
      assert.equal(await page.locator('#assay-traces .mark').count(),run.pairs*2)
      const old = adapterHistory.components[host].summary[name]
      const current = run.summary[name]
      const ratios = current.paired_speedups
      const range = Math.min(...ratios).toFixed(2)+'× to '+Math.max(...ratios).toFixed(2)+'×'
      const count = ratios.filter(n => n > 1).length
      assert.ok((await page.textContent('#assay-method')).startsWith(`The gem was faster in ${count} of ${run.pairs} pairs (${range}).`))
      if (name==='issue_card') {
        assert((await page.textContent('#assay-method')).includes(current.inputs+' Redmine issue titles'))
        assert((await page.textContent('#assay-method')).includes('all five calls for one card'))
      }
      if (old) {
        assert.equal(old.inputs_sha256, current.inputs_sha256)
        assert.equal(old.outputs_sha256, current.outputs_sha256)
      }
      await checkHistory('assay-history', old && [old.stock_ns, old.adapter_ns], [current.stock_ns, current.adapter_ns])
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
  console.log('ActiveSupport selections, links, ratios and process medians passed')
  assert.match(await page.textContent('#assay-source'), /blood-ruby-activesupport/)
  const exampleData = await page.evaluate(async () => (await fetch('/blood-ruby/results/issue-cards.json')).json())
  await page.click('#issue-cli summary')
  const exampleCommand = await page.textContent('#issue-command')
  for(const input of exampleData.inputs[10]) assert(exampleCommand.includes(JSON.stringify(input)))
  assert.equal(await page.textContent('#issue-expected'),exampleData.outputs[10].join('\n'))
  assert(exampleCommand.includes('blood-ruby-activesupport -v 0.14.0'))
  assert(await page.isVisible('#issue-command'))
  for (const width of [320, 700, 800, 1440]) {
    await page.setViewportSize({width,height:860})
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,'Standalone example width '+width)
  }
  await page.click('#issue-cli summary')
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
  const compatibility = page.locator('#rails .rail-details')
  assert.equal(await compatibility.evaluate(d=>d.open),false)
  await compatibility.locator('summary').press('Enter')
  await page.waitForSelector('#load-summary:visible')
  const detail = await page.textContent('#load-summary')
  assert(detail.includes(formatted(progress.locales.values)))
  assert(detail.includes('BigDecimal '+progress.decimal.version))
  assert(detail.includes('synchronized reads in concurrent-ruby'))
  assert(detail.includes('Redmine boot without native adapters'))
  if (!progress.load.redmine.match) assert(detail.includes('nokogiri/nokogiri'))
  assert(progress.load.gzip.match && detail.includes('gzip round trip passed'))
  assert(progress.load.concurrent_map.match)
  assert(progress.load.rouge.match && detail.includes('Ruby highlighting with Rouge passed'))
  assert((await page.textContent('#parser-summary')).includes('Installed gems'))
  await compatibility.locator('summary').click()
  await page.waitForSelector('#load-summary',{state:'hidden'})
  const [standalone, suite] = await page.evaluate(() => Promise.all(['pages','redmine-vm'].map(async id =>
    (await fetch('/blood-ruby/results/'+id+'.json')).json())))
  assert.equal(standalone.sha256['bin/blood-ruby'], progress.sha256)
  for (const engine of Object.values(standalone.summary)) {
    assert((await page.textContent('#rails-label')).includes('SQLite '+engine.sqlite))
  }
  const batch = await page.evaluate(async () => (await fetch('/blood-ruby/results/batch.json')).json())
  const highlights = await page.locator('.release-summary strong').evaluateAll(nodes =>
    Object.fromEntries(nodes.map(node=>[node.dataset.highlight,[node.textContent,node.closest('a').getAttribute('href')]])))
  const middle = rows=>{
    const values = [...rows].sort((a,b)=>a-b)
    return (values[Math.floor((values.length-1)/2)]+values[Math.floor(values.length/2)])/2
  }
  const checkTime = (key, a, b, link)=>{
    const value = +(100*(b/a-1)).toFixed(1)
    assert.deepEqual(highlights[key],[(value>0?'+':'')+value.toFixed(1).replace('-','−')+'%',link])
  }
  assert.deepEqual(highlights.specs,[(delta>=0?'+':'')+formatted(delta).replace('-','−'),'?change=new#rubyspec'])
  for (const name of ['floats','fibonacci','integers']) {
    checkTime(name,middle(batch.previous.samples[name].cpu_ms),middle(batch.samples[name]['blood-ruby'].cpu_ms),
      '?metric=batch&program='+name+'&clock=cpu#compare')
  }
  for (const [key,timer] of [['cpu_ns','cpu'],['ns','wall']]) {
    checkTime(key,standalone.summary.previous[key].warm,standalone.summary['blood-ruby'][key].warm,
      '?rails=app&timer='+timer+'&against=previous#rails')
  }
  const pageSummary = await page.textContent('#page-summary')
  for (const config of ['stock','adapter','yaml','text']) {
    assert(pageSummary.includes(progress.summary.requests[config].six_pages_ms.toFixed(1)+' ms'))
  }
  const vmRuns = suite.results['blood-ruby']
  const claims = await page.textContent('#vm-tests')
  for (const key of ['tests','assertions']) assert(claims.includes(formatted(vmRuns[key])))
  assert.equal(await page.getAttribute('[data-rails="app"]','aria-pressed'),'true')
  for (const timer of ['wall','cpu','memory']) {
    await page.click('[data-page-timer="'+timer+'"]')
    const memory = timer==='memory'
    const metric = timer==='wall'?'ns':'cpu_ns'
    const {cruby:a,'blood-ruby':b} = standalone.summary
    const ratio = memory?b.peak_rss_kib/a.peak_rss_kib:b[metric].warm/a[metric].warm
    assert.equal(await page.textContent('#rail-figure'),ratio.toFixed(2)+'×')
    const row = (a,b,digits)=>[a.toFixed(digits),b.toFixed(digits),(b/a).toFixed(2)+'×']
    const expected = memory ? [row(a.peak_rss_kib/1024,b.peak_rss_kib/1024,1)] : [
      ...['boot','first','warm'].map(key=>row(a[metric][key]/1e6,b[metric][key]/1e6,1)),
      ...Object.keys(a[metric].routes).map(route=>row(a[metric].routes[route]/1e6,b[metric].routes[route]/1e6,2))
    ]
    assert.deepEqual(await page.locator('#rail-values tr').evaluateAll(rs=>rs.map(r=>
      [...r.querySelectorAll('td')].map(td=>td.textContent))), expected)
    const link = new URL(await page.getAttribute('#rails-share','href'))
    assert.equal(link.searchParams.get('rails'),'app')
    assert.equal(link.searchParams.get('timer'),timer)
    assert.equal(await page.getAttribute('#rail-data','href'),'/blood-ruby/results/pages.json')
    for (const width of [320,390,720,970,1440]) {
      await page.setViewportSize({width,height:800})
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,timer+' rails overflow')
      assert(await page.locator('#rail-values td').evaluateAll(cells=>cells.every(td=>td.scrollWidth<=td.clientWidth+1)))
    }
  }
  assert.equal(standalone.sha256.previous,progress.previous.sha256)
  assert.equal(standalone.sha256.fixtures,suite.inputs_sha256['db/blood_ruby.sqlite3'])
  assert((await page.textContent('#rail-note')).includes('756 responses'))
  assert.equal(await page.isVisible('[data-direct="adapter"]'),false)
  await page.click('[data-direct="previous"]')
  for (const timer of ['memory','wall','cpu']) {
    await page.click('[data-page-timer="'+timer+'"]')
    const {previous:a,'blood-ruby':b} = standalone.summary
    const metric = timer==='wall'?'ns':'cpu_ns'
    const change = (x,y) => {
      const pct = 100*(y/x-1)
      return Math.abs(pct)<.05?'0.0%':(y>x?'+':'')+pct.toFixed(1)+'%'
    }
    const row = (x,y,n) => [x.toFixed(n),y.toFixed(n),change(x,y)]
    const cells = timer==='memory' ? [row(a.peak_rss_kib/1024,b.peak_rss_kib/1024,1)] : [
      ...['boot','first','warm'].map(k=>row(a[metric][k]/1e6,b[metric][k]/1e6,1)),
      ...Object.keys(a[metric].routes).map(k=>row(a[metric].routes[k]/1e6,b[metric].routes[k]/1e6,2))
    ]
    assert.equal(await page.textContent('#rail-figure'),cells[timer==='memory'?0:2][2])
    assert.deepEqual(await page.locator('#rail-values tr').evaluateAll(rs=>rs.map(r=>
      [...r.querySelectorAll('td')].map(td=>td.textContent))),cells)
    const share = new URL(await page.getAttribute('#rails-share','href'))
    assert.equal(share.searchParams.get('timer'),timer)
    assert.equal(share.searchParams.get('against'),'previous')
    if (timer!=='memory') assert.match(await page.textContent('#rail-caption'),/\d of 6 groups/)
    else if (cells[0][2]==='0.0%') {
      assert((await page.textContent('#rail-caption')).includes(formatted(Math.abs(b.peak_rss_kib-a.peak_rss_kib))+' KiB'))
    }
    await page.setViewportSize({width:320,height:760})
    assert(await page.locator('#rail-values td').evaluateAll(cells=>cells.every(td=>td.scrollWidth<=td.clientWidth+1)))
  }
  await page.click('[data-direct="stock"]')
  await page.click('[data-rails="issues"]')
  assert.equal(await page.getAttribute('#rail-data','href'),'/blood-ruby/results/redmine.json')
  assert.equal(await page.isVisible('#rail-timers'),false)
  const rates = progress.database_summary
  assert.equal(await page.textContent('#rail-figure'),(rates['blood-ruby'].call_us/rates.ruby.call_us).toFixed(2)+'×')
  assert.equal(await page.locator('#rail-values tr').count(),2)
  await page.click('[data-rails="replay"]')
  assert.equal(await page.textContent('#rail-figure'), progress.summary.replay.underscore.speedup.toFixed(2)+'×')
  for (const metric of ['pages','fresh','warm','cpu','replay']) {
    await page.setViewportSize({width:1180,height:820})
    await page.click('[data-rails="'+metric+'"]')
    const expectedRows = metric==='pages' ? 7 : Object.keys(progress.summary[metric==='replay'?'replay':'direct']).length
    assert.equal(await page.locator('#rail-values tr').count(),expectedRows)
    assert.equal(await page.locator('#rail-values progress').count(),2*expectedRows)
    assert.equal(await page.getAttribute('[data-rails="'+metric+'"]','aria-pressed'),'true')
    assert(!/NaN|undefined/.test(await page.innerText('#rails')))
    assert.equal(await page.isVisible('#rail-configs'),metric==='pages')
    assert.equal(await page.isVisible('#page-history'),metric==='pages')
    if (metric==='pages') {
      const {requests} = progress.summary
      assert.equal(await page.textContent('#rail-stock-time'),requests.stock.six_pages_ms.toFixed(2)+' ms')
      for (const key of ['yaml','text','adapter']) {
        const button = page.locator('[data-config="'+key+'"]')
        await button.click()
        const ms = requests[key].six_pages_ms
        const old = adapterHistory.pages.six_pages_ms
        await checkHistory('page-history', [old.stock, old[key]], [requests.stock.six_pages_ms, ms])
        const delta = (ms/requests.stock.six_pages_ms-1)*100
        assert.equal(await button.getAttribute('aria-pressed'),'true')
        assert.equal(await button.locator('span').textContent(),ms.toFixed(2)+' ms')
        assert.equal(await page.textContent('#rail-figure'),(delta>0?'+':'')+delta.toFixed(1)+'%')
        assert.equal(await page.textContent('#rail-values tr:last-child td:last-child'),ms.toFixed(2))
        const note = await page.textContent('#rail-note')
        assert(note.includes('to '+requests[key].yaml.stringio_requires+'.'))
        assert(note.includes(requests[key].process_medians_ms.length*7+' requests per route'))
        const groups = progress.request_cycles || []
        if (groups.length) {
          const faster = groups.filter(({six_pages_ms: times})=>times[key]<times.stock).length
          assert((await page.textContent('#rail-caption')).includes(faster+' of '+groups.length+' groups of 16 processes'))
        }
        for (const {six_pages_ms: times} of groups) {
          const delta = (times[key]/times.stock-1)*100
          assert((await page.textContent('#rail-caption')).includes(delta.toFixed(1)+'%'))
        }
        for (const width of [320,720,1440]) {
          await page.setViewportSize({width,height:800})
          assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,key+' overflow at '+width)
        }
      }
    }
    const vmMode = metric==='fresh' || metric==='warm' || metric==='cpu'
    assert.equal(await page.isVisible('#rail-direct'),vmMode)
    if (vmMode) {
      const key = metric==='fresh'?'process_ms':metric==='cpu'?'cpu_us':'call_us'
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
      await page.click('[data-direct="previous"]')
      const pair = Object.values(progress.summary.direct)
      assert.equal(await page.textContent('#rail-base'),'v0.13')
      assert.equal(await page.textContent('#rail-engine'),'v0.14')
      const comparison = new URL(await page.getAttribute('#rails-share','href'))
      assert.equal(comparison.hash,'#rails')
      assert.equal(comparison.searchParams.get('rails'),metric)
      assert.equal(comparison.searchParams.get('against'),'previous')
      assert.equal(comparison.searchParams.get('task'),'diff')
      assert.deepEqual(await page.locator('#rail-values tr').evaluateAll(rs=>rs.map(r=>
        [...r.querySelectorAll('td')].map(td=>td.textContent))), pair.map(r=>{
        const a = r.previous[key], b = r['blood-ruby'][key]
        return [a.toFixed(3), b.toFixed(3), (b>a?'+':'')+(100*(b/a-1)).toFixed(1)+'%']
      }))
      const tasks = page.locator('[data-rail-task]')
      assert.equal(await tasks.count(),Object.keys(progress.summary.direct).length)
      for (const [task, values] of Object.entries(progress.summary.direct)) {
        const control = page.locator('[data-rail-task="'+task+'"]')
        await control.press('Enter')
        assert.equal(await control.getAttribute('aria-pressed'),'true')
        assert(await control.evaluate(b=>b===document.activeElement))
        const target = new URL(await page.getAttribute('#rails-share','href'))
        assert.equal(target.searchParams.get('task'),task)
        assert((await page.textContent('#rail-caption')).includes(values['blood-ruby'][key].toFixed(3)))
        assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320,task+' overflow')
      }
      await page.click('[data-rail-task="keys"]')
      await page.click('[data-direct="adapter"]')
      assert.equal(await page.getAttribute('[data-rail-task="keys"]','aria-pressed'),'true')
      assert((await page.textContent('#rail-caption')).includes('strings and back to symbols'))
      await page.click('[data-direct="stock"]')
      await page.click('[data-rail-task="diff"]')
    }
    for (const width of [320,375,720,940,1440]) {
      await page.setViewportSize({width,height:800})
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width,metric+' overflow at '+width)
    }
  }
  assert(progress.load.active_support.match && progress.load.rails_stack.match)
  assert(detail.includes('ActiveSupport with all core extensions passed'))
  for (const [mode, count] of [['api',2],['tags',2]]) {
    await page.click('[data-rails="'+mode+'"]')
    assert.equal(await page.locator('#rail-values tr').count(),count)
    assert.equal(await page.isVisible('#rail-direct'),false)
    assert.equal(await page.isVisible('#rail-configs'),false)
    const {controller: api,attributes: tags} = progress.summary
    const ratio = mode==='api'?api['blood-ruby'].call_us/api.ruby.call_us:tags.tags.speedup
    assert.equal(await page.textContent('#rail-figure'),ratio.toFixed(2)+'×')
    assert((await page.textContent('#rail-caption')).includes(mode==='api'?'HTTP 200':formatted(tags.hits)))
    assert(!/NaN|undefined/.test(await page.innerText('#rails')))
    for(const width of [320,720,1440]) {
      await page.setViewportSize({width,height:800})
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
      assert(await page.locator('#rail-values td').evaluateAll(cells=>cells.every(td=>td.scrollWidth<=td.clientWidth+1)))
    }
  }
  await page.click('[data-rails="replay"]')
  for (const width of [320,375,430,720,800,950,1024,1440]) {
    await page.setViewportSize({width,height:800})
    const content = await page.evaluate(()=>document.documentElement.scrollWidth)
    assert.equal(content,width,'overflow at '+width)
  }
  if (!process.env.POSTER) assert.deepEqual(failures,[])
  console.log('Redmine page, VM, adapter, controller and attribute reports passed')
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
  if (changedChecks) {
    await page.waitForSelector('#case-rows small')
  } else {
    await page.waitForSelector('#spec-empty')
    assert.equal(await page.textContent('#spec-matches'),'0')
    assert(await page.isHidden('#spec-map'))
    assert(await page.isHidden('#case-rows small'))
  }
  assert.equal(await page.inputValue('#case-filter'),'checks')
  assert(await page.isVisible('#spec-clear'))
  await page.click('#spec-clear')
  assert(await page.isHidden('#spec-clear'))
  assert.equal(await page.inputValue('#case-filter'),'all')
  // Exercise real example links from this release, including entries a
  // previous run could not reach because the file never finished.
  for (const status of ['incomplete','error','fail','pass']) {
    const fixture = Object.entries(history.files).find(([, [notes]])=>notes.some(([,v])=>v===status))
    if (!fixture) continue
    const [file,[notes]] = fixture
    const key = status==='pass'?'checks':'new'
    const prior = notes.filter(([,v,n])=>(v==='pass' && n>0)===(key==='checks'))
      .sort(([a],[b])=>a-b)
      .map(([,v,n])=>v==='incomplete'?'file incomplete':v==='absent'?'no result':v+' · '+formatted(n))
    const count = prior.length
    const target = new URL('?spec='+file+'&examples='+key+'#rubyspec',url)
    await page.goto(target.href)
    await page.waitForSelector('#case-rows small')
    assert.equal(await page.inputValue('#case-filter'),key)
    assert.equal(await exampleRows.count(),count)
    const labels = await page.locator('#case-rows small').allTextContents()
    assert.equal(labels.length,count)
    assert.deepEqual(labels,prior.map(previous=>'v'+base.version+' · '+previous))
    assert.equal(new URL(await page.getAttribute('#spec-link','href')).searchParams.get('examples'),key)
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320)
  }
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320)
  await page.setViewportSize({width:1440,height:820})
  await page.click('[data-metric="batch"]')
  await page.click('[data-time-source="cpu_ms"]')
  await page.click('[data-delta="floats"]')
  const chartTarget = await page.getAttribute('#comparison-share','href')
  await page.goto(chartTarget)
  await page.waitForSelector('#release-delta')
  assert.equal(await page.getAttribute('#comparison-share','href'),chartTarget)
  assert.equal(await page.inputValue('#sample'),'floats')
  assert.equal(await page.getAttribute('[data-time-source="cpu_ms"]','aria-pressed'),'true')
  for (const [mode, option] of [['app','[data-direct="previous"]'],['warm','[data-direct="previous"]'],['pages','[data-config="yaml"]']]) {
    await page.click('[data-rails="'+mode+'"]')
    await page.click(option)
    const target = await page.getAttribute('#rails-share','href')
    const values = await page.textContent('#rail-values')
    await page.goto(target)
    await page.waitForSelector('.rail-metrics')
    assert.equal(await page.getAttribute('#rails-share','href'),target)
    assert.equal(await page.getAttribute(option,'aria-pressed'),'true')
    assert.equal(await page.textContent('#rail-values'),values)
  }
  await page.addInitScript(()=>{
    const get = HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext = function(kind,...args) {
      return kind==='webgl2' ? null : get.call(this,kind,...args)
    }
  })
  const examples = await page.evaluate(async () => (await fetch('/blood-ruby/results/issue-cards.json')).json())
  const examplePanel = page.locator('#issue-calls')
  const hashes = components.ruby.summary.issue_card
  assert.equal(examples.inputs.length, hashes.inputs)
  for (const name of ['inputs','outputs']) {
    assert.equal(createHash('sha256').update(JSON.stringify(examples[name])).digest('hex'), hashes[name+'_sha256'])
  }
  await page.selectOption('#assay-op', 'issue_card')
  const timing = await page.textContent('#assay-ratio')
  await examplePanel.locator('summary').click()
  await page.setViewportSize({width:320,height:800})
  for (let i=0; i<hashes.inputs; i++) {
    const j = (i+10)%hashes.inputs
    const [title,field,model] = examples.inputs[j].map(s=>JSON.stringify(s))
    assert.deepEqual(await examplePanel.locator('code').allTextContents(),
      [title+'.parameterize',title+'.truncate_words(3)',field+'.humanize',model+'.camelize.titleize'])
    assert.deepEqual(await examplePanel.locator('samp').allTextContents(),examples.outputs[j])
    assert(await examplePanel.locator('code span').evaluateAll(nodes=>nodes.every(node=>
      node.getBoundingClientRect().height <= parseFloat(getComputedStyle(node).lineHeight)+1)))
    assert.equal(new URL(await page.getAttribute('#assay-share','href')).searchParams.get('card'),String(j+1))
    assert.equal(await page.textContent('#assay-ratio'),timing)
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320)
    await page.click('#issue-next')
  }
  await page.press('#issue-prev','Enter')
  const issueLink = await page.getAttribute('#assay-share','href')
  assert.equal(new URL(issueLink).searchParams.get('card'), '10')
  await page.goto(issueLink)
  await page.waitForSelector('#issue-calls[open]')
  assert.equal(await page.getAttribute('#assay-share','href'),issueLink)
  assert.deepEqual(await examplePanel.locator('samp').allTextContents(),examples.outputs[9])
  await examplePanel.locator('summary').click()
  await page.waitForFunction(()=>!new URL(document.querySelector('#assay-share').href).searchParams.has('card'))
  console.log('The 14 issue examples match the benchmark, preserve timings and support links')
  await page.setViewportSize({width:1440,height:820})
  await page.click('[data-host="truffleruby"]')
  await page.selectOption('#assay-op','truncate_bytes')
  await page.goto(await page.getAttribute('#assay-share','href'))
  await page.waitForSelector('.assay-plot')
  await page.waitForSelector('#load-summary:not(:empty)',{state:'attached'})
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

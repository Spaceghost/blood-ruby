import {strict as assert} from 'node:assert'
import {createHash} from 'node:crypto'
import {readFile} from 'node:fs/promises'
import {chromium} from 'playwright-core'

const base = new URL(process.argv[2] || 'http://127.0.0.1:38851/blood-ruby/')
const read = path => readFile(new URL('../'+path,import.meta.url),'utf8')
const expected = JSON.parse(await read('bench/expected.json'))
const release = JSON.parse(await read('results/single.json'))
const browser = await chromium.launch({executablePath:process.env.CHROME})
try {
  const page = await browser.newPage({reducedMotion:'reduce'})
  const failures = []
  page.on('pageerror',e=>failures.push(e.message))
  const ready = () => page.waitForFunction(()=>document.querySelector('#status').textContent==='Exit 0')
  const check = async name => {
    await ready()
    assert.equal(await page.textContent('#filename'),name+'.rb')
    const source = await page.inputValue('#code')
    assert.equal(source,await read('bench/'+name+'.rb'))
    assert.equal(createHash('sha256').update(source).digest('hex'),release.programs_sha256[name])
    assert.equal(await page.textContent('#console'),expected[name])
    assert(await page.isVisible('#program-check'))
    assert.equal(await page.textContent('#check-output'),'Output matches the benchmark.')
    assert.equal(new URL(await page.getAttribute('#example-link','href')).search,'?program='+name)
  }
  await page.goto(base.href)
  await ready()
  assert(!await page.isVisible('#program-check'))
  await page.click('[data-metric=compat]')
  assert(!await page.isVisible('#try-program'))
  await page.click('[data-metric=batch]')
  for (const name of Object.keys(expected)) {
    await page.selectOption('#sample',name)
    const target = new URL(await page.getAttribute('#try-program','href'))
    assert.equal(target.hash,'#play')
    assert.equal(target.searchParams.get('program'),name)
    assert.equal(target.searchParams.get('metric'),'batch')
    await page.click('#try-program')
    await check(name)
    await page.click('#back-to-compare')
    assert.equal(await page.inputValue('#sample'),name)
  }

  const open = async name => {
    const url = new URL(base)
    url.searchParams.set('program',name)
    url.hash = 'play'
    await page.goto(url.href)
  }
  await page.setViewportSize({width:320,height:820})
  await open('floats')
  await check('floats')
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),320)
  await page.click('#dump')
  await page.waitForFunction(()=>document.querySelector('#status').textContent==='Compiled')
  assert.equal(await page.textContent('#check-output'),'Original benchmark.')
  await page.fill('#code','puts "draft"')
  await page.click('#run')
  await ready()
  assert.equal(await page.textContent('#check-output'),'Edited program.')
  assert.equal(new URL(await page.getAttribute('#example-link','href')).search,'?program=floats')
  await page.click('[data-example=facets]')
  await ready()
  assert(!await page.isVisible('#program-check'))
  await page.click('#try-program')
  await ready()
  assert.equal(await page.inputValue('#code'),'puts "draft"')
  await page.click('#reset')
  await check('floats')
  await open('constructor')
  await ready()
  assert.equal(await page.textContent('#filename'),'facets.rb')

  // Give this tab an incorrect expectation, leaving the actual source intact.
  await page.route('**/results/programs.json',async route=>{
    const response = await route.fetch()
    const data = await response.json()
    data.startup.expected = 'wrong'
    await route.fulfill({response,json:data})
  },{times:1})
  await open('startup')
  await ready()
  assert.equal(await page.textContent('#check-output'),'Output differs from the benchmark.')
  assert.deepEqual(failures,[])
  console.log('All ten benchmark programs matched in WebAssembly. Checked links, drafts, bytecode, reset and mismatch detection.')
} finally {
  await browser.close()
}

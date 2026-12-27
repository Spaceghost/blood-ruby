const $ = id => document.getElementById(id)
const code = $('code')
const examples = {
  facets: code.value,
  pairs: `# Try changing the budget for a matched pair.
prices = {"Rose" => 80, "Oval" => 95, "Step" => 120}
budget = 400
cheapest = prices.values.min

# Stop the endless stream when no cut can fit.
pairs = Enumerator.product((1..), prices)
offers = pairs.lazy.take_while do |ct, _|
  2 * ct * cheapest <= budget
end

offers.each do |ct, (cut, price)|
  total = 2 * ct * price
  next if total > budget
  puts "◆ #{cut.ljust(5)}  2 × #{ct} ct  $#{total}"
end`,
  julia: `# Change c to redraw the Julia set.
c = -0.4 + 0.6i
ink = "   ·.:░▒▓██"
limit = 3 * (ink.size - 1)
(-12..12).each do |y|
  row = ""
  (-32..32).each do |x|
    z = x / 20.0 + (y / 10.0).i
    n = 0
    while n < limit && z.abs2 <= 4
      z = z * z + c
      n += 1
    end
    row << ink[n / 3]
  end
  puts row
end`,
  cuts: `require "csv"
require "erb"

# Each block represents a quarter carat.
lots = CSV.parse(<<~CSV, headers: true)
  cut,carats
  Rose,4.25
  Oval,2.75
  Brilliant,5.50
  Cushion,3.00
CSV

stamp = ERB.new("<%= cut %>  ◆  <%= mass %>")
lots.each do |lot|
  cut = lot["cut"].ljust(9)
  ct = lot["carats"].to_f
  mass = format("%4.2f ct", ct)
  puts stamp.result(binding)
  puts "▰" * (ct * 4).to_i
end`,
  wire: `require "uri"
require "base64"

# A label from a Windows-1252 archive.
raw = [0x93, 0x52, 0x75, 0x62, 0x79, 0x94]
label = raw.pack("C*")
label.force_encoding("Windows-1252")
name = label.encode("UTF-8")

query = URI.encode_www_form(gem: name, lot: 7)
url = URI("https://spacegho.st/blood-ruby")
url.query = query

puts name
puts Base64.strict_encode64(label)
puts url
p URI.decode_www_form(url.query)`,
  patterns: `# Sort a parcel of stones by weight.
parcel = { origin: "Mogok", stones: [
  [:ruby, 42], [:garnet, 7], [:ruby, 19]
] }

parcel => { origin:, stones: }
puts "Shipment from #{origin}"
stones.each do |stone|
  case stone
  in [:ruby, weight] if weight > 20
    puts "◆ Reserve · #{weight} ct"
  in [name, weight]
    puts "◇ #{name.capitalize} · #{weight} ct"
  end
end`,
  packet: `# Four ASCII bytes, one network-order count,
# a compact integer and a double.
layout = "a4nwG"
record = ["RUBY", 42, 2026, 1.25]
packet = record.pack(layout)

puts "#{packet.bytesize} bytes"
puts packet.unpack1("H*")
puts [packet].pack("m0")

name, count, lot, weight = packet.unpack(layout)
puts "Lot #{lot} · #{name} × #{count}"
puts "#{count * weight} carats"`,
  gzip: `require "zlib"

stones = [:ruby, :garnet, :spinel].product([7, 19, 42])
wire = Marshal.dump(stones * 200)
packet = Zlib.gzip(wire, level: 9)
payload = Zlib.gunzip(packet)

puts "#{wire.bytesize} bytes → #{packet.bytesize} bytes"
puts "CRC32 #{Zlib.crc32(payload).to_s(16)}"
puts "Verified #{Marshal.load(payload).size} entries" if payload == wire`,
  scanner: `require "strscan"

scan = StringScanner.new("◆ ruby 42, garnet 19, spinel 7")
mark = scan.getch
puts "#{mark} #{scan.pos} bytes, #{scan.charpos} character"

total = 0
while scan.skip(/[ ,]+/)
  gem = scan.scan(/[a-z]+/)
  scan.skip(/ +/)
  count = scan.scan_integer
  puts "#{gem.upcase} × #{count}"
  total += count
end
puts "#{total} stones"`,
  invoice: `require "yaml"
require "bigdecimal/util"

order = YAML.safe_load(<<~YAML)
  ruby: "19.95"
  garnet: "6.74"
  spinel: "3.30"
YAML

subtotal = order.values.sum { |s| s.to_d }
tax = (subtotal * "0.0825".to_d).round(2, :half_even)
puts "Stones: $#{subtotal.to_s("F")}"
puts "Tax: $#{tax.to_s("F")}"
puts "Total: $#{(subtotal + tax).to_s("F")}"`,
  closures: `def counter(step)
  value = 0
  -> { value += step }
end

next_cut = counter(7)
5.times { puts next_cut.call }`,
  inheritance: `class Stone
  def description
    "a gemstone"
  end
end

class Ruby < Stone
  def description
    "#{super} cut in Blood"
  end
end

puts Ruby.new.description`,
  primes: `def prime?(n)
  i = 2
  while i * i <= n
    return false if n % i == 0
    i += 1
  end
  true
end

p (2..50).select { |n| prime?(n) }`
}
let example = 'facets', job, timeout, showingDump = false, version = 0
let runtime
const drafts = {...examples}
let programs, loading

// Only built-in benchmarks can be opened by URL. Edits stay in this tab.
async function benchmark(name) {
  terminate()
  const ticket = version
  $('status').textContent = 'Loading program…'
  try {
    loading ??= fetch('/blood-ruby/results/programs.json').then(response=>{
      if (!response.ok) throw new Error('Program download failed')
      return response.json()
    })
    programs = await loading
  } catch {
    loading = null
    if (ticket === version) $('status').textContent = 'Program unavailable · try again'
    return
  }
  if (ticket !== version) return
  if (!Object.hasOwn(programs,name)) return choose('facets')
  examples[name] = programs[name].source
  drafts[name] ??= examples[name]
  choose(name)
}

function checkProgram(status, text) {
  const active = programs && Object.hasOwn(programs,example)
  $('program-check').hidden = !active
  if (!active) return
  const original = programs[example]
  const label = $('check-output')
  const edited = code.value !== original.source
  const checked = !edited && !showingDump && status===0
  const mismatch = checked && text!==original.expected
  label.classList.toggle('mismatch',mismatch)
  label.textContent = edited ? 'Edited program.' : !checked ? 'Original benchmark.' :
    mismatch ? 'Output differs from the benchmark.' : 'Output matches the benchmark.'
}

// Paint tokens under a plain textarea. User code never becomes markup.
function highlight() {
  const colors = $('colors')
  const source = code.value
  const tokens = /#[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|%w\[[^\]]*\]|\b(?:class|module|def|return|unless|if|else|while|do|end|super|true|false|nil|puts|p|yield|break|next|self|case|in|then|using|refine)\b|\b\d+(?:\.\d+)?r?i?\b/g
  colors.replaceChildren()
  let pos = 0
  for (const hit of source.matchAll(tokens)) {
    colors.append(source.slice(pos,hit.index))
    const mark = document.createElement('span')
    mark.className = hit[0][0]==='#'?'comment':/["'%]/.test(hit[0][0])?'str':/\d/.test(hit[0][0])?'num':'kw'
    mark.textContent = hit[0]
    colors.append(mark)
    pos = hit.index+hit[0].length
  }
  colors.append(source.slice(pos)+'\n')
  $('gutter').textContent = source.split('\n').map((_,i)=>i+1).join('\n')
  $('editor').classList.add('colored')
  sync()
}

function sync() {
  $('colors').scrollTop = $('gutter').scrollTop = code.scrollTop
  $('colors').scrollLeft = code.scrollLeft
}

function terminate() {
  ++version
  clearTimeout(timeout)
  job?.terminate()
  job = null
  $('run').textContent = '▶  Run'
}

function finish({text,status}) {
  terminate()
  checkProgram(status,text)
  $('console').textContent = text || '(no output)'
  $('console').classList.toggle('error',status!==0)
  $('console').classList.toggle('julia', example==='julia' && !showingDump && status===0 &&
    /^(?:[ ·.:░▒▓█]{65}\n){25}$/.test(text))
  $('console').scrollTo(0,0)
  $('status').textContent = status!==0 ? 'Exit '+status : showingDump ? 'Compiled' : 'Exit 0'
}

async function run(dump=false) {
  terminate()
  const ticket = version
  const source = code.value
  showingDump = dump
  checkProgram()
  $('out').setAttribute('aria-pressed',!dump)
  $('dump').setAttribute('aria-pressed',dump)
  if (source.length > 32768) return finish({status:1,text:'The playground accepts up to 32,768 characters.'})
  $('status').textContent = 'Loading VM…'
  try {
    runtime ??= fetch('/blood-ruby/blood-ruby.wasm').then(async response=>{
      if (!response.ok) throw new Error('VM download failed')
      return WebAssembly.compile(await response.arrayBuffer())
    })
    const module = await runtime
    if (ticket !== version) return
    job = new Worker('/blood-ruby/run.js')
    $('run').textContent = '■  Stop'
    // Slow worker downloads and WebAssembly initialization don't consume the
    // program's execution budget. Ignore replies from a cancelled submission.
    job.onmessage = ({data})=>{
      if (ticket !== version) return
      if (!data.started) return finish(data)
      clearTimeout(timeout)
      $('status').textContent = dump ? 'Compiling…' : 'Running…'
      timeout = setTimeout(()=>finish({status:1,text:'Stopped after 3 seconds. The playground limits long-running programs.'}),3000)
    }
    job.onerror = ()=>{
      if (ticket === version) finish({status:1,text:'Interpreter stopped unexpectedly.'})
    }
    timeout = setTimeout(()=>finish({status:1,text:'The VM took too long to load. Try again.'}),20000)
    job.postMessage({module,source,dump})
  } catch {
    runtime = null
    if (ticket === version) finish({status:1,text:'Could not start WebAssembly. Check your connection and try again.'})
  }
}

function choose(next) {
  example = next
  document.querySelectorAll('[data-example]').forEach(b=>b.setAttribute('aria-pressed',b.dataset.example===next))
  $('filename').textContent = next+'.rb'
  // Share only the built-in program name. Drafts stay in this tab.
  const link = new URL(location.pathname,location.origin)
  link.searchParams.set(programs && Object.hasOwn(programs,next) ? 'program' : 'example',next)
  link.hash = 'play'
  $('example-link').href = link
  code.value = drafts[next]
  code.scrollTo(0,0)
  highlight()
  run()
}

function changed(){
  terminate()
  drafts[example]=code.value
  checkProgram()
  $('status').textContent = 'Edited · run again'
  highlight()
}
code.addEventListener('input',changed)
code.addEventListener('keydown',e=>{
  if ((e.ctrlKey||e.metaKey) && e.key==='Enter') {
    e.preventDefault()
    run()
  }
})
code.addEventListener('scroll',sync)
$('run').onclick = ()=>job ? finish({status:130,text:'Stopped.'}) : run()
$('reset').onclick = ()=>{drafts[example]=examples[example];choose(example)}
$('out').onclick = ()=>run()
$('dump').onclick = ()=>run(true)
document.querySelectorAll('[data-example]').forEach(b=>b.onclick=()=>choose(b.dataset.example))
for (const id of ['copy','copy-result']) {
  const b = $(id), label = b.textContent
  let pending
  b.onclick = async ()=>{
    clearTimeout(pending)
    try {
      await navigator.clipboard.writeText(id==='copy'?code.value:$('console').textContent)
      b.textContent = 'Copied!'
    } catch {
      b.textContent = 'Select to copy'
    }
    pending = setTimeout(()=>b.textContent=label,1400)
  }
}
$('try-program').onclick = event=>{
  if (event.button!==0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
  event.preventDefault()
  const name = new URL(event.currentTarget.href).searchParams.get('program')
  location.hash = 'play'
  benchmark(name)
}
const query = new URLSearchParams(location.search)
const requested = query.get('example')
if (query.has('program') && location.hash==='#play' && !requested) benchmark(query.get('program'))
else choose(Object.hasOwn(examples,requested) ? requested : 'facets')

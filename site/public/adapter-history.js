// Historical adapter runs have separate controls. Never treat their
// wall times as an interleaved comparison of the two standalone VMs.
export const historyData = fetch('/blood-ruby/results/adapters-v0.12.0.json')
  .then(response => response.ok ? response.json() : null).catch(() => null)

function effect(stock, adapted) {
  const change = (adapted / stock - 1) * 100
  return (change < 0 ? '−' : '+') + Math.abs(change).toFixed(1) + '%'
}

function cell(tag, text) {
  const node = document.createElement(tag)
  node.textContent = text
  return node
}

function compare(panel, earlier, current, unit, report) {
  if (!earlier) {
    panel.hidden = true
    return
  }
  const summary = cell('summary', 'Time vs stock Rails  ·  0.12  ' + effect(...earlier) +
    '   /   0.13  ' + effect(...current))
  const table = document.createElement('table')
  const heading = table.createTHead().insertRow()
  for (const title of ['Gem','Stock','Enabled','Change']) {
    const th = cell('th', title)
    th.scope = 'col'
    heading.append(th)
  }
  const body = table.createTBody()
  const format = n => n.toFixed(unit === 'ns' ? 1 : 2) + ' ' + unit
  for (const [release, [stock, adapted]] of [['0.12', earlier], ['0.13', current]]) {
    const row = body.insertRow()
    const name = cell('th', release)
    name.scope = 'row'
    row.append(name, cell('td', format(stock)), cell('td', format(adapted)), cell('td', effect(stock, adapted)))
  }
  const explanation = cell('p', 'Separate benchmark runs. Each percentage compares the selected adapter with stock Rails in the same run. Negative means less time. ')
  const link = cell('a', 'See the 0.12 report ↗')
  link.className = 'text-link'
  link.href = 'https://github.com/Spaceghost/blood-ruby/blob/v0.12.0/results/' + report + '.md'
  explanation.append(link)
  panel.replaceChildren(summary, table, explanation)
  panel.hidden = false
}

export function componentHistory(history, run, name) {
  const past = history?.components[run.engine]
  const old = past?.summary[name]
  const now = run.summary[name]
  const same = old && past.ruby === run.ruby && past.active_support === run.active_support &&
    old.inputs_sha256 === now.inputs_sha256 && old.outputs_sha256 === now.outputs_sha256
  const micro = same && Math.max(old.stock_ns, old.adapter_ns, now.stock_ns, now.adapter_ns) >= 2000
  const values = r => micro ? [r.stock_ns / 1000, r.adapter_ns / 1000] : [r.stock_ns, r.adapter_ns]
  compare(document.getElementById('assay-history'), same && values(old), values(now), micro ? 'µs' : 'ns', 'components')
}

export function pageHistory(history, run, selected) {
  const past = history?.pages
  const old = past?.six_pages_ms
  const tasks = run.summary.requests
  const same = old?.[selected] && Object.entries(past.versions).every(([name, v]) => run.versions[name] === v) &&
    JSON.stringify(past.routes) === JSON.stringify(Object.keys(tasks.stock.pages))
  compare(document.getElementById('page-history'), same && [old.stock, old[selected]],
    [tasks.stock.six_pages_ms, tasks[selected].six_pages_ms], 'ms', 'redmine')
}

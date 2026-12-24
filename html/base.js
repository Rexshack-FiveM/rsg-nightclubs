// Small helpers for all pages.
function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat(Infinity)) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}
const NS = 'http://www.w3.org/2000/svg'
const PATHS = {
  close: 'M6 6l12 12M18 6L6 18', play: 'M7 4l13 8-13 8z', pause: 'M8 5v14M16 5v14', next: 'M5 5l10 7-10 7zM19 5v14', loop: 'M17 2l4 4-4 4M3 11V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4M21 13v2a3 3 0 0 1-3 3H3',
  shuffle: 'M16 3h5v5M4 20L21 3M21 16v5h-5M15 15l6 6M4 4l5 5', volume: 'M4 9v6h4l5 5V4L8 9zM16.5 8.5a5 5 0 0 1 0 7M19 6a9 9 0 0 1 0 12', up: 'M12 19V5M6 11l6-6 6 6', down: 'M12 5v14M6 13l6 6 6-6',
  trash: 'M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14', plus: 'M12 5v14M5 12h14', check: 'M5 12l5 5L20 7', disc: 'M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18M12 10a2 2 0 1 0 0 4a2 2 0 1 0 0-4', list: 'M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01',
  search: 'M11 4a7 7 0 1 0 0 14a7 7 0 1 0 0-14M21 21l-5-5', light: 'M9 18h6M10 21h4M12 3a6 6 0 0 0-4 10c1 1 1 2 1 2h6s0-1 1-2a6 6 0 0 0-4-10', pad: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z', brush: 'M4 20c4 0 5-2 5-4l-1-1c-3 0-4 2-4 5M9 15L20 4l-1-1L8 14',
  gear: 'M4 7h10M18 7h2M4 17h2M10 17h10M14 7a2 2 0 1 0 4 0a2 2 0 1 0-4 0M6 17a2 2 0 1 0 4 0a2 2 0 1 0-4 0', move: 'M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3', copy: 'M9 9h11v11H9zM5 15H4V4h11v1', back: 'M15 5l-7 7 7 7', edit: 'M4 20l1-5L16 4l4 4L9 19z', pin: 'M12 21s7-6 7-12a7 7 0 0 0-14 0c0 6 7 12 7 12',
}
function icon(name) {
  const svg = document.createElementNS(NS, 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('aria-hidden', 'true')
  const path = document.createElementNS(NS, 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

let labels = {}
const list = (x) => (Array.isArray(x) ? x : []) // an empty Lua table can arrive as an object
const t = (key, ...args) => args.reduce((text, a) => text.replace('%s', () => a), labels[key] ?? key)
const el = (id) => document.getElementById(id)

async function post(name, data = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    return (await res.json()) || { ok: false, err: 'err_generic' }
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}
function toast(text, good) {
  document.querySelector('.toast')?.remove()
  const box = h('div', { class: good ? 'toast good' : 'toast', role: 'alert' }, text)
  document.body.append(box)
  setTimeout(() => box.remove(), 3500)
}
const complain = (res) => toast(t(res.err || 'err_generic', ...list(res.args)))

const typing = { onfocus: () => post('typing', { on: true }), onblur: () => post('typing', { on: false }) }
const iconButton = (name, label, onclick, extra = {}) => h('button', { class: 'x', title: label, 'aria-label': label, onclick, ...extra }, icon(name))
const button = (cls, text, onclick, extra = {}) => h('button', { class: `btn ${cls}`.trim(), onclick, ...extra }, text)
const check = (text, on, onclick, extra = {}) => h('button', { class: 'check', 'aria-pressed': String(!!on), onclick, ...extra }, h('span', { class: 'box' }, on ? '✓' : ''), h('span', {}, text))
const clock = (s) => {
  s = Math.max(0, Math.floor(s || 0))
  const two = (n) => String(n).padStart(2, '0')
  return s >= 3600 ? `${Math.floor(s / 3600)}:${two(Math.floor(s / 60) % 60)}:${two(s % 60)}` : `${Math.floor(s / 60)}:${two(s % 60)}`
}

// Sends the last value at most every 250 ms while a slider moves.
const waiting = {}
function soon(name, run) {
  const w = (waiting[name] ||= {})
  w.run = run
  w.timer ||= setTimeout(() => { w.timer = null; w.run() }, 250)
}
function slider(label, value, { min, max, step = 1, show = (v) => v }, change, extra = {}) {
  const out = h('output', {}, String(show(value)))
  const input = h('input', { type: 'range', min, max, step, value: String(value), 'aria-label': label, oninput: () => { out.textContent = String(show(Number(input.value))); change(Number(input.value)) }, ...extra })
  return h('label', { class: 'slider' }, h('span', {}, label), input, out)
}
function colour(label, value, change) {
  const input = h('input', { type: 'color', value, 'aria-label': label, oninput: () => change(input.value) })
  return h('label', { class: 'colour' }, input, h('span', {}, label))
}
function choice(label, value, options, change, extra = {}) {
  return h('label', { class: 'field' }, h('span', {}, label), h('select', { onchange: (e) => change(e.target.value), ...extra }, options.map(([v, text]) => h('option', { value: v, selected: v === value }, text))))
}

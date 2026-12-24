// Every player's own colours. Four colours make the whole theme; the advanced mode changes each of the 17 separately.
const TOKENS = ['bg', 'panel', 'raised', 'line', 'text', 'muted', 'accent', 'on-accent', 'accent-soft', 'good', 'good-soft', 'warn', 'warn-soft', 'go', 'on-go', 'stop', 'on-stop']
const THEMES = {
  night: { bg: '#14171d', panel: '#1e232c', accent: '#60a5fa', text: '#ffffff' },
  club: { bg: '#170f22', panel: '#271a38', accent: '#c084fc', text: '#fdf4ff' },
  ember: { bg: '#1a1310', panel: '#2b201a', accent: '#fbbf24', text: '#fff7ed' },
  paper: { bg: '#f3f4f6', panel: '#ffffff', accent: '#1d4ed8', text: '#111827' },
}
const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16))
const hex = (c) => '#' + c.map((v) => Math.round(Math.min(255, Math.max(0, v))).toString(16).padStart(2, '0')).join('')
const mix = (a, b, share) => { const x = rgb(a), y = rgb(b); return hex(x.map((v, i) => v + (y[i] - v) * share)) }
const bright = (c) => { const [r, g, b] = rgb(c).map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4 }); return 0.2126 * r + 0.7152 * g + 0.0722 * b }
const contrast = (a, b) => { const x = bright(a), y = bright(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }
const readable = (on) => (contrast('#ffffff', on) >= contrast('#0b0e13', on) ? '#ffffff' : '#0b0e13')

function derive(s) {
  const dark = bright(s.bg) < 0.4
  const good = dark ? '#2dd4bf' : '#00664c'
  const warn = dark ? '#fb923c' : '#9a3c00'
  return { bg: s.bg, panel: s.panel, raised: mix(s.panel, s.text, 0.1), line: mix(s.panel, s.text, 0.2), text: s.text, muted: mix(s.text, s.panel, 0.32), accent: s.accent, 'on-accent': readable(s.accent),
    'accent-soft': mix(s.panel, s.accent, 0.2), good, 'good-soft': mix(s.panel, good, 0.16), warn, 'warn-soft': mix(s.panel, warn, 0.16), go: '#007a5a', 'on-go': '#ffffff', stop: '#b84800', 'on-stop': '#ffffff' }
}
const isHex = (v) => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v)

const Theme = { simple: { ...THEMES.night }, own: {}, advanced: false }
try {
  const saved = JSON.parse(localStorage.getItem('rsg-nightclubs-theme') || 'null')
  for (const k of Object.keys(Theme.simple)) if (isHex(saved?.simple?.[k])) Theme.simple[k] = saved.simple[k]
  for (const k of TOKENS) if (isHex(saved?.own?.[k])) Theme.own[k] = saved.own[k]
  Theme.advanced = saved?.advanced === true
} catch { /* nothing saved, or not readable: the normal colours */ }

function applyTheme(save) {
  const all = { ...derive(Theme.simple), ...(Theme.advanced ? Theme.own : {}) }
  for (const k of TOKENS) document.documentElement.style.setProperty(`--${k}`, all[k])
  if (save) { try { localStorage.setItem('rsg-nightclubs-theme', JSON.stringify(Theme)) } catch { /* kept until the game closes */ } }
  return all
}
applyTheme()

function themeView(redraw) {
  const now = applyTheme()
  const set = (run) => { run(); applyTheme(true) }
  return [
    h('h3', {}, t('th_ready')),
    h('div', { class: 'wrap' }, Object.entries(THEMES).map(([name, s]) => h('button', { class: 'swatch', onclick: () => { set(() => { Theme.simple = { ...s }; Theme.own = {} }); redraw() } },
      Object.values(s).map((c) => { const dot = h('i'); dot.style.background = c; return dot }), t(`th_${name}`)))),
    h('h3', {}, t('th_four')),
    h('div', { class: 'wrap' }, ['bg', 'panel', 'accent', 'text'].map((k) => colour(t(`tk_${k}`), Theme.simple[k], (v) => set(() => { Theme.simple[k] = v })))),
    contrast(now.text, now.panel) < 4.5 ? h('p', { class: 'note bad' }, t('th_contrast')) : null,
    h('div', { class: 'gap' }, check(t('th_advanced'), Theme.advanced, () => { set(() => { Theme.advanced = !Theme.advanced }); redraw() })),
    Theme.advanced ? h('div', { class: 'wrap' }, TOKENS.map((k) => colour(t(`tk_${k}`), now[k], (v) => set(() => { Theme.own[k] = v })))) : null,
    Theme.advanced ? button('', t('th_reset'), () => { set(() => { Theme.own = {} }); redraw() }) : null,
  ]
}

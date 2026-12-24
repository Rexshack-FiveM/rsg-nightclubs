// The DJ page, and everybody's own sound settings.
const dj = el('dj')
const own = el('sound')
const D = { open: false, tab: 'queue', details: {}, live: {}, got: 0, songs: null, where: 'files', text: '', lists: null, listId: null, busy: false, prefs: {}, emitter: null, pick: null }
const PADS = ['airhorn', 'applause', 'siren', 'drumroll', 'scratch', 'laser', 'riser', 'drop', 'whistle', 'bell']
const EFFECTS = ['light', 'laser', 'smoke', 'fire']

const position = () => (D.live.now ? D.live.at + (D.live.paused ? 0 : (Date.now() - D.got) / 1000) : 0)

async function ask(name, a, b, c) {
  const res = await post(name, { a, b, c })
  if (!res.ok) { complain(res); return null }
  return res
}

/* the length of a file, read before it is added; YouTube tells it later */
function probe(song) {
  if (song.kind === 'youtube' || song.len > 0) return song.len
  const src = song.kind === 'file' ? `media/${encodeURIComponent(song.ref)}` : song.ref
  if (song.kind !== 'file' && !/^https:\/\//.test(src)) return 0
  if (/youtu\.?be/.test(src)) return 0
  return new Promise((done) => {
    const a = document.createElement('audio')
    const end = (v) => { clearTimeout(timer); a.removeAttribute('src'); a.load(); done(v) }
    const timer = setTimeout(() => end(0), 4000)
    a.preload = 'metadata'
    a.onloadedmetadata = () => end(Number.isFinite(a.duration) ? Math.ceil(a.duration) : 0)
    a.onerror = () => end(0)
    a.src = src
  })
}
async function add(song, how) {
  if (D.busy) return false
  D.busy = true
  dj.classList.add('busy')
  const wanted = { kind: song.kind, ref: song.ref, len: await probe(song) }
  const res = how === 'request' ? await ask('request', wanted) : how === 'list' ? await ask('playlist', 'add', D.pick, wanted) : await ask('add', wanted, how === 'next')
  D.busy = false
  dj.classList.remove('busy')
  if (res?.lists) D.lists = list(res.lists)
  if (res) toast(how === 'list' ? t('added_list') : how === 'request' ? t('asked', res.title) : t('added', res.title), true)
  return !!res
}

/* pieces */
const cover = (song) => (song?.art ? h('img', { class: 'art', src: song.art, alt: '', loading: 'lazy', onerror: (e) => e.target.replaceWith(h('span', { class: 'art' }, icon('disc'))) }) : h('span', { class: 'art' }, icon('disc')))
const length = (song) => h('small', {}, song.len ? clock(song.len) : '–:––')
function row(song, buttons, sub) {
  return h('div', { class: 'row' }, cover(song), h('div', { class: 'grow' }, h('div', { class: 'title' }, song.title), sub ? h('small', {}, sub) : null), length(song), buttons)
}
const songButtons = (song) => [
  D.details.mine ? [iconButton('plus', t('add_end'), () => add(song)), iconButton('next', t('add_next'), () => add(song, 'next'))]
    : D.details.ask && D.details.dj ? iconButton('plus', t('ask_song'), () => add(song, 'request')) : null,
  D.pick && song.fromList !== D.pick ? iconButton('list', t('add_list', list(D.lists).find((l) => l.id === D.pick)?.name || ''), () => add(song, 'list')) : null]

/* tabs */
function queueView() {
  const q = list(D.details.queue)
  const requests = list(D.details.requests)
  const mine = D.details.mine
  return [
    requests.length ? [h('h3', {}, t('requests')), requests.map((r) => row(r, mine ? [iconButton('check', t('accept'), () => ask('answer', r.token, true)), iconButton('close', t('refuse'), () => ask('answer', r.token, false))] : h('small', {}, t('waiting')), r.by))] : null,
    h('div', { class: 'line' }, h('h3', { class: 'grow' }, t('queue_count', q.length)), mine && q.length ? button('', t('queue_clear'), () => ask('clear')) : null),
    q.length ? q.map((s, i) => row(s, [
      mine ? [iconButton('play', t('play_now'), () => ask('playnow', s.token)), iconButton('up', t('move_up'), () => ask('move', s.token, i), { disabled: i === 0 }), iconButton('down', t('move_down'), () => ask('move', s.token, i + 2), { disabled: i === q.length - 1 })] : null,
      D.pick ? iconButton('list', t('add_list', list(D.lists).find((l) => l.id === D.pick)?.name || ''), () => add(s, 'list')) : null,
      mine ? iconButton('trash', t('remove'), () => ask('remove', s.token)) : null], `${i + 1} · ${s.by || ''}`)) : h('p', { class: 'note' }, t(mine ? 'queue_empty_dj' : 'queue_empty')),
  ]
}

let searchBox
async function search() {
  const text = D.text
  const where = D.where
  const res = where === 'popular' ? await ask('popular') : await ask('search', where, text)
  if (!res || text !== D.text || where !== D.where) return
  D.songs = list(res.songs)
  draw()
}
const isLink = (text) => /^https?:\/\//i.test(text.trim())
async function enter() {
  if (!isLink(D.text)) return search()
  if (!D.details.mine && !(D.details.ask && D.details.dj)) return toast(t('err_not_dj'))
  if (await add({ ref: D.text.trim(), len: 0 }, D.details.mine ? 'end' : 'request')) { D.text = ''; searchBox.value = '' }
}
function songsView() {
  searchBox ||= h('input', { type: 'text', maxLength: 250, ...typing, oninput: () => { D.text = searchBox.value; if (['files', 'mixes'].includes(D.where) && !isLink(D.text)) soon('search', search) }, onkeydown: (e) => { if (e.key === 'Enter') enter() } })
  if (!D.songs && !D.asked) { D.asked = true; search() } // the songs of the server show at once
  const words = t(D.where === 'youtube' ? 'find_youtube' : 'find_files')
  searchBox.placeholder = words
  searchBox.setAttribute('aria-label', words)
  const tab = (name) => h('button', { class: 'pill', 'aria-pressed': String(D.where === name), onclick: () => { D.where = name; D.songs = null; draw(); if (name !== 'youtube' || D.text) search() } }, t(`where_${name}`))
  return [
    h('div', { class: 'line' }, searchBox, button('go', t('find'), enter)),
    h('div', { class: 'wrap' }, D.mixes ? tab('mixes') : null, tab('files'), D.canSearch ? tab('youtube') : null, tab('popular')),
    D.canSearch ? null : h('p', { class: 'note' }, t('no_key')),
    D.songs ? (D.songs.length ? D.songs.map((s) => row(s, songButtons(s))) : h('p', { class: 'note' }, t('nothing_found'))) : null,
  ]
}

async function lists(...args) {
  const res = args.length ? await ask('playlist', ...args) : await ask('playlists')
  if (!res) return false
  D.lists = list(res.lists)
  if (!D.lists.some((l) => l.id === D.listId)) D.listId = null
  if (!D.lists.some((l) => l.id === D.pick)) D.pick = null
  draw()
  return true
}
function textLine(value, label, run) {
  const input = h('input', { type: 'text', maxLength: 40, value, placeholder: label, 'aria-label': label, ...typing, onkeydown: (e) => { if (e.key === 'Enter') go() } })
  const go = () => { if (input.value.trim()) run(input.value.trim()) }
  return h('div', { class: 'line' }, input, button('go', t('save'), go))
}
function listsView() {
  if (!D.lists) { lists(); return h('p', { class: 'note' }, '…') }
  const open = D.lists.find((l) => l.id === D.listId)
  if (!open) return [
    textLine('', t('list_new'), (name) => lists('create', false, name)),
    D.lists.length ? D.lists.map((l) => h('div', { class: 'row' }, h('span', { class: 'art' }, icon('list')), h('button', { class: 'open grow', onclick: () => { D.listId = l.id; D.sure = false; draw() } }, h('div', { class: 'title' }, l.name), h('small', {}, t('songs_count', list(l.songs).length))),
      D.details.mine ? iconButton('play', t('list_play'), () => playList(l)) : null)) : h('p', { class: 'note' }, t('list_none')),
  ]
  const songs = list(open.songs)
  return [
    h('div', { class: 'line' }, iconButton('back', t('back'), () => { D.listId = null; draw() }), h('h2', { class: 'grow' }, open.name), D.details.mine ? button('go', t('list_play'), () => playList(open)) : null,
      button(D.sure ? 'stop' : '', t(D.sure ? 'sure' : 'remove'), () => { if (D.sure) lists('delete', open.id); else { D.sure = true; draw() } })),
    check(t('list_collect'), D.pick === open.id, () => { D.pick = D.pick === open.id ? null : open.id; draw() }),
    h('p', { class: 'note' }, t('list_collect_help')),
    songs.map((s, i) => row(s, [songButtons({ ...s, fromList: open.id }), iconButton('trash', t('remove'), () => lists('take', open.id, i + 1))])),
    h('h3', {}, t('list_rename')), textLine(open.name, t('list_name'), (name) => lists('rename', open.id, name)),
  ]
}
async function playList(l) { const res = await ask('queuelist', l.id); if (res) toast(t('list_queued', res.count), true) }

const taps = []
function tap() {
  const now = performance.now()
  if (taps.length && now - taps.at(-1) > 2000) taps.length = 0
  taps.push(now)
  if (taps.length > 8) taps.shift()
  if (taps.length > 2) looks({ bpm: Math.min(220, Math.max(40, Math.round(60000 * (taps.length - 1) / (taps.at(-1) - taps[0])))) }, true)
}
let changes = {}
function looks(change, redraw) {
  const now = D.live.looks
  for (const [k, v] of Object.entries(change)) {
    if (k === 'own' || typeof v !== 'object') now[k] = v; else now[k] = { ...now[k], ...v }
    changes[k] = now[k]
  }
  soon('looks', () => { const send = changes; changes = {}; ask('looks', send) })
  if (redraw) draw()
}
function lightsView() {
  const L = D.live.looks
  const presets = list(D.presets).map((p) => [p, t(`preset_${p}`)])
  const has = (kind) => list(D.emitters).some((e) => e.kind === kind)
  const single = L.own && !Array.isArray(L.own) ? L.own : {}
  const kinds = EFFECTS.filter(has)
  const crowd = D.crowd ? choice(t('crowd_energy'), L.crowd || 'auto', ['auto', 'low', 'med', 'high'].map((x) => [x, t(`energy_${x}`)]), (v) => looks({ crowd: v })) : null
  if (!kinds.length) return crowd || h('p', { class: 'note' }, t('no_lights'))
  const change = (i, v) => { const all = { ...single, [i]: { ...single[i], ...v } }; if (!Object.values(all[i]).some(Boolean)) delete all[i]; looks({ own: all }, true) }
  const count = {}
  const emitters = list(D.emitters).map((e) => { count[e.kind] = (count[e.kind] || 0) + 1; return { ...e, name: `${t(`kind_${e.kind}`)} ${count[e.kind]}` } })
  const chosen = emitters.find((e) => e.i === D.emitter)
  const o = chosen ? single[chosen.i] || {} : {}
  return [
    h('div', { class: 'wrap' }, colour(t('colour_one'), L.one, (v) => looks({ one: v })), colour(t('colour_two'), L.two, (v) => looks({ two: v })),
      slider(t('speed'), L.speed, { min: 0.1, max: 4, step: 0.1, show: (v) => `${v.toFixed(1)}×` }, (v) => looks({ speed: v }))),
    h('div', { class: 'wrap' }, slider(t('bpm'), Math.round(L.bpm), { min: 40, max: 220 }, (v) => looks({ bpm: v })), button('', t('tap'), tap)),
    crowd ? h('div', { class: 'gap' }, crowd) : null,
    h('div', { class: 'cards' }, kinds.map((k) => h('section', { class: 'card' }, check(t(`kinds_${k}`), L[k].on, () => looks({ [k]: { on: !L[k].on } }, true)),
      k === 'smoke' ? null : choice(t('preset'), L[k].preset, presets, (v) => looks({ [k]: { preset: v } })),
      slider(t('level'), Math.round(L[k].level * 100), { min: 0, max: 100, show: (v) => `${v}%` }, (v) => looks({ [k]: { level: v / 100 } }))))),
    h('h3', {}, t('single')),
    h('div', { class: 'wrap' }, emitters.map((e) => h('button', { class: `pill${single[e.i]?.off ? ' off' : ''}`, 'aria-pressed': String(D.emitter === e.i), onclick: () => { D.emitter = D.emitter === e.i ? null : e.i; draw() } }, `${single[e.i]?.off ? '✕ ' : single[e.i] ? '• ' : ''}${e.name}`))),
    chosen ? h('section', { class: 'card' }, h('div', { class: 'wrap' }, check(t('single_on'), !o.off, () => change(chosen.i, { off: !o.off })),
      chosen.kind === 'smoke' ? null : choice(t('preset'), o.preset || '', [['', t('as_all')], ...presets], (v) => change(chosen.i, { preset: v || null })),
      chosen.kind === 'fire' ? null : colour(t('own_colour'), o.colour || L.one, (v) => { single[chosen.i] = { ...single[chosen.i], colour: v }; looks({ own: { ...single } }) }),
      single[chosen.i] ? button('', t('as_all'), () => change(chosen.i, { off: null, colour: null, preset: null })) : null)) : null,
  ]
}
const padsView = () => [h('div', { class: 'pads' }, [...PADS.map((p) => [`:${p}`, t(`pad_${p}`)]), ...list(D.sounds).map((f) => [f, f.replace(/\.\w+$/, '')])].map(([name, text]) => h('button', { class: 'pad', onclick: () => ask('sound', name) }, icon('volume'), h('span', {}, text))))]

function prefsView(redraw) {
  const p = D.prefs
  const set = (v, again) => { Object.assign(p, v); soon('prefs', () => post('prefs', p)); if (again) redraw() }
  return [
    slider(t('my_volume'), p.volume, { min: 0, max: 100, show: (v) => `${v}%` }, (v) => set({ volume: v })),
    h('div', { class: 'stack' },
      check(t('my_mute'), p.mute, () => set({ mute: !p.mute }, true)), check(t('my_video'), p.video, () => set({ video: !p.video }, true)),
      check(t('my_lights'), p.lights, () => set({ lights: !p.lights }, true)), check(t('my_crowd'), p.crowd, () => set({ crowd: !p.crowd }, true)), check(t('my_calm'), p.calm, () => set({ calm: !p.calm }, true))),
    h('p', { class: 'note' }, t('my_help')),
    D.live.now && !(D.open && D.details.mine) ? button('go', t('dance'), () => post('dance')) : null,
  ]
}

/* the player on the left */
let seek, times
function deck() {
  const { now, paused, volume } = D.live
  const mine = D.details.mine
  const loops = { off: 'all', all: 'one', one: 'off' }
  times = h('div', { class: 'times' })
  seek = h('input', { type: 'range', class: 'seek', min: 0, max: Math.max(1, now?.len || 1), step: 1, value: String(position()), disabled: !mine || !now?.len, 'aria-label': t('seek'),
    onpointerdown: () => { D.dragging = true }, onchange: () => { D.dragging = false; ask('seek', Number(seek.value)) }, oninput: () => { D.dragging = true; tick() } })
  D.dragging = false
  return h('aside', { class: 'deck' },
    h('div', { class: 'cover' }, now?.art ? h('img', { src: now.art, alt: '' }) : icon('disc')),
    h('div', { class: 'title big' }, now ? now.title : t('silent')), h('small', {}, now ? t('put_on_by', now.by || '?') : ''),
    seek, times,
    mine ? h('div', { class: 'keys' },
      iconButton('shuffle', t('shuffle'), () => ask('mode', false, !D.details.shuffle), { 'aria-pressed': String(!!D.details.shuffle) }),
      h('button', { class: 'x main', title: t(paused ? 'play' : 'pause'), 'aria-label': t(paused ? 'play' : 'pause'), disabled: !now, onclick: () => ask('pause', !paused) }, icon(paused || !now ? 'play' : 'pause')),
      iconButton('next', t('next'), () => ask('next'), { disabled: !now && !list(D.details.queue).length }),
      h('button', { class: 'x', title: t(`loop_${D.details.loop}`), 'aria-label': t(`loop_${D.details.loop}`), 'aria-pressed': String(D.details.loop !== 'off'), onclick: () => ask('mode', loops[D.details.loop]) }, icon('loop'), D.details.loop === 'one' ? h('b', {}, '1') : null)) : null,
    mine ? slider(t('volume'), volume, { min: 0, max: 100, show: (v) => `${v}%` }, (v) => { D.live.volume = v; soon('volume', () => ask('volume', v)) }, { onpointerdown: () => { D.sliding = true }, onpointerup: () => { D.sliding = false } }) : null)
}
function tick() {
  if (!D.open || !seek) return
  if (D.stale && !occupied()) return draw()
  const now = D.live.now
  const at = D.dragging ? Number(seek.value) : now?.len ? Math.min(position(), now.len) : position()
  if (!D.dragging) seek.value = String(at)
  times.replaceChildren(h('span', {}, now ? clock(at) : ''), h('span', {}, now ? (now.len ? clock(now.len) : '–:––') : ''))
}
setInterval(tick, 500)

const TABS = { queue: ['list', queueView], songs: ['search', songsView], lists: ['disc', listsView], lights: ['light', lightsView, true], pads: ['pad', padsView, true], theme: ['brush', () => themeView(draw)], me: ['volume', () => prefsView(draw)] }

// Somebody types, picks a colour or drags: news from the server waits until that is over.
function occupied() {
  const a = document.activeElement
  return D.dragging || D.sliding || !!a && a !== searchBox && dj.contains(a) && (a.type === 'text' || a.type === 'color')
}
function refresh() { if (occupied()) D.stale = true; else draw() }

function draw() {
  if (!D.open) return
  D.stale = false
  const d = D.details
  if (TABS[D.tab][2] && !d.mine) D.tab = 'queue'
  const old = dj.querySelector('.view')
  const scroll = old && D.drawn === D.tab ? old.scrollTop : 0
  const typed = document.activeElement === searchBox && searchBox
  const badge = list(d.requests).length
  dj.replaceChildren(
    h('header', { class: 'head' }, h('span', { class: 'logo' }, icon('disc')), h('h2', { class: 'grow' }, D.label),
      h('span', { class: d.dj ? 'chip on' : 'chip' }, d.mine ? t('you_play') : d.dj ? t('plays', d.dj) : t('decks_free')),
      d.mine ? button('stop', t('leave'), () => ask('leave')) : !d.dj && d.may ? button('go', t('take'), () => ask('take')) : null, iconButton('close', t('close'), () => post('close'))),
    h('div', { class: 'body' }, deck(), h('div', { class: 'main' },
      h('nav', {}, Object.entries(TABS).filter(([, x]) => !x[2] || d.mine).map(([name, x]) => h('button', { class: 'tab', 'aria-pressed': String(D.tab === name), onclick: () => { D.tab = name; draw() } }, icon(x[0]), t(`tab_${name}`), name === 'queue' && badge ? h('b', {}, badge) : null))),
      h('div', { class: 'view' }, !d.mine && !d.may && D.tab === 'queue' ? h('p', { class: 'note' }, t('not_allowed')) : null, D.tab === 'songs' && !d.mine ? h('p', { class: 'note' }, t(d.ask ? (d.dj ? 'guest_ask' : 'guest_wait') : 'guest_no')) : null, TABS[D.tab][1]()))))
  dj.querySelector('.view').scrollTop = scroll
  D.drawn = D.tab
  if (typed && D.tab === 'songs') typed.focus()
  tick()
}

function drawOwn() {
  own.replaceChildren(h('header', { class: 'head' }, h('span', { class: 'logo' }, icon('volume')), h('h2', { class: 'grow' }, t('my_title')), iconButton('close', t('close'), () => post('close'))),
    h('div', { class: 'view' }, h('p', { class: 'note' }, D.label ? (D.live.now ? t('my_now', D.live.now.title, D.label) : D.label) : t('my_nothing')), prefsView(drawOwn)))
}

window.addEventListener('message', ({ data }) => {
  if (data.labels) { labels = data.labels; D.prefs = data.prefs }
  if (data.action === 'dj') {
    Object.assign(D, { open: true, tab: 'queue', label: data.label, details: data.details, live: data.live, got: Date.now(), canSearch: data.search, sounds: data.sounds, emitters: data.emitters, presets: data.presets,
      songs: null, where: data.files || !data.mixes ? 'files' : 'mixes', mixes: data.mixes, crowd: data.crowd, text: '', lists: null, listId: null, pick: null, emitter: null, asked: false, busy: false, sliding: false, dragging: false })
    if (searchBox) searchBox.value = ''
    dj.hidden = false
    draw()
  }
  if (data.action === 'live' && D.open) {
    // Own changes to the lights and the volume come back a moment later: a slider that is being moved stays where it is.
    const before = D.live
    const same = before.now?.token === data.live.now?.token && before.now?.len === data.live.now?.len && before.paused === data.live.paused && before.dj === data.live.dj
    D.live = data.live
    D.got = Date.now()
    if (D.details.mine && (waiting.looks?.timer || same)) D.live.looks = before.looks
    if (D.details.mine && (waiting.volume?.timer || D.sliding)) D.live.volume = before.volume
    if (!same) refresh(); else tick()
  }
  if (data.action === 'details' && D.open) {
    const was = D.details.mine
    D.details = data.details
    if (data.details.mine && !was && D.tab === 'queue' && !list(data.details.queue).length && !D.live.now) D.tab = 'songs'
    refresh()
  }
  if (data.action === 'sound') {
    Object.assign(D, { label: data.label, live: data.live || {} })
    own.hidden = false
    drawOwn()
  }
  if (data.action === 'close') {
    D.open = false
    dj.hidden = own.hidden = true
    document.querySelector('.toast')?.remove()
  }
})
window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !(dj.hidden && own.hidden && el('creator').hidden)) post('close') })

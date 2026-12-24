// The station creator for staff. It sits at the right edge, so that the draft in the world stays visible.
const creator = el('creator')
const C = { open: false, data: null, id: false, draft: null, part: null, tab: 'parts', busy: false, sure: null, dirty: false }
const EFFECT = ['light', 'laser', 'smoke', 'fire']

async function work(name, data) {
  if (C.busy) return null
  C.busy = true
  creator.classList.add('busy')
  const res = await post(name, data)
  C.busy = false
  creator.classList.remove('busy')
  if (!res.ok) { complain(res); return null }
  return res
}
const sendDraft = () => post('ed_draft', { id: C.id, parts: C.draft ? C.draft.parts : false })
const sendPart = (i) => { C.dirty = true; soon(`part${i}`, () => { if (C.draft?.parts[i]) post('ed_part', { i: i + 1, part: C.draft.parts[i] }) }) }
const choose = (i) => { C.part = i; post('ed_select', { i: i === null ? false : i + 1 }); drawCreator() }

function edit(station) {
  C.id = station ? station.id : false
  C.draft = station ? { label: station.label, parts: list(station.parts).map((p) => ({ ...p, pos: { ...p.pos }, rot: { ...p.rot } })), jobs: Array.isArray(station.jobs) ? {} : { ...station.jobs }, citizens: list(station.citizens).slice(), ace: station.ace || '', public: station.public, requests: station.requests, blip: station.blip }
    : { label: '', parts: [], jobs: {}, citizens: [], ace: '', public: false, requests: true, blip: false }
  Object.assign(C, { part: null, tab: 'parts', sure: null, dirty: !station })
  sendDraft()
  drawCreator()
}
async function toList() {
  C.draft = null
  C.sure = null
  await sendDraft()
  const res = await work('ed_list')
  if (res) C.data = res
  drawCreator()
}
async function save() {
  const d = C.draft
  const res = await work('ed_save', { id: C.id, station: { ...d, parts: d.parts } })
  if (!res) return
  toast(t('saved'), true)
  toList()
}

/* parts */
const room = (kind) => C.draft.parts.filter((p) => p.kind === kind).length < C.limits[kind]
function fresh(kind) {
  const p = { kind, pos: { x: 0, y: 0, z: 0 }, rot: { x: kind === 'light' ? -30 : kind === 'laser' ? -5 : 0, y: 0, z: 0 } }
  if (C.models[kind]) p.model = C.models[kind][0]
  for (const [name, size] of Object.entries(C.sizes[kind] || {})) p[name] = size[2]
  return p
}
async function place(i, isNew, pick) {
  if (C.busy) return false
  C.busy = true
  creator.hidden = true
  const res = await post('ed_place', { i: i + 1, fresh: isNew, pick: pick === true })
  C.busy = false
  creator.hidden = !C.open
  if (res.pos) Object.assign(C.draft.parts[i], { pos: res.pos, rot: res.rot })
  if (res.done) C.dirty = true
  drawCreator()
  return res.done === true
}
async function addPart(part, pick) {
  if (C.busy) return
  if (!room(part.kind)) return toast(t('err_limit'))
  C.draft.parts.push(part)
  const i = C.draft.parts.length - 1
  C.part = i
  await sendDraft()
  if (await place(i, true, pick)) return
  C.draft.parts.splice(i, 1)
  C.part = null
  await sendDraft()
  drawCreator()
}
async function wholeStage() {
  const res = await work('ed_stage')
  if (!res) return
  C.draft.parts = res.parts
  C.part = null
  C.dirty = true
  await sendDraft()
  drawCreator()
}

function nudge(i, group, axis, by) {
  const p = C.draft.parts[i]
  p[group][axis] = Math.round((p[group][axis] + by) * 1000) / 1000
  if (group === 'rot') p.rot[axis] = ((p.rot[axis] % 360) + 360) % 360
  sendPart(i)
  drawCreator()
}
function axis(i, group, name, label, step) {
  const p = C.draft.parts[i]
  const value = p[group][name]
  const input = h('input', { type: 'number', step, value: String(Math.round(value * 100) / 100), 'aria-label': label, ...typing, onchange: () => { const v = Number(input.value); if (Number.isFinite(v)) { p[group][name] = v; sendPart(i) } } })
  return h('div', { class: 'axis' }, h('span', {}, label), h('button', { class: 'x', 'aria-label': `${label} −`, onclick: (e) => nudge(i, group, name, e.shiftKey ? -step * 10 : -step) }, '−'), input, h('button', { class: 'x', 'aria-label': `${label} +`, onclick: (e) => nudge(i, group, name, e.shiftKey ? step * 10 : step) }, '+'))
}

function partForm(i) {
  const p = C.draft.parts[i]
  const kind = p.kind
  const set = (k, v) => { p[k] = v; sendPart(i) }
  const models = C.models[kind]
  const names = (m) => (m === '' ? t('model_none') : kind === 'fire' ? t(`fire_${m}`) : kind === 'crowd' ? t(`crowd_${m}`) : m)
  return h('section', { class: 'card' },
    h('div', { class: 'line' }, h('h2', { class: 'grow' }, `${i + 1} ${t(`kind_${kind}`)}`), button('go', t('place'), () => place(i)), iconButton('copy', t('copy'), () => addPart(JSON.parse(JSON.stringify(p))), { disabled: !room(kind) }),
      iconButton('trash', t('remove'), async () => { C.draft.parts.splice(i, 1); C.part = null; C.dirty = true; await sendDraft(); choose(null) })),
    models ? choice(t(kind === 'fire' ? 'effect' : kind === 'crowd' ? 'crowd_style' : 'model'), p.model, (models.includes(p.model) ? models : [...models, p.model]).map((m) => [m, names(m)]), (v) => { set('model', v); drawCreator() }) : null,
    kind === 'prop' ? h('label', { class: 'field' }, h('span', {}, t('model_own')), h('input', { type: 'text', maxLength: 60, value: p.model, ...typing, onchange: (e) => { if (/^\w+$/.test(e.target.value.trim())) set('model', e.target.value.trim()) } })) : null,
    Object.entries(C.sizes[kind] || {}).map(([name, [min, max]]) => slider(t(`size_${name}`), p[name], { min, max, step: name === 'rays' || name === 'count' ? 1 : max > 30 ? 1 : 0.1, show: (v) => Math.round(v * 10) / 10 }, (v) => set(name, v))),
    kind === 'speaker' ? h('p', { class: 'note' }, t('speaker_help')) : null,
    kind === 'crowd' ? h('p', { class: 'note' }, t('crowd_help')) : null,
    EFFECT.includes(kind) ? h('div', { class: 'wrap' }, kind === 'smoke' ? null : choice(t('preset'), p.preset || '', [['', t('as_all')], ...list(C.presets).map((x) => [x, t(`preset_${x}`)])], (v) => set('preset', v || undefined)),
      kind === 'fire' ? null : [check(t('own_colour'), !!p.colour, () => { set('colour', p.colour ? undefined : '#60a5fa'); drawCreator() }), p.colour ? colour(t('own_colour'), p.colour, (v) => set('colour', v)) : null]) : null,
    h('h3', {}, t('fine')),
    h('div', { class: 'axes' }, axis(i, 'pos', 'x', 'X', 0.05), axis(i, 'pos', 'y', 'Y', 0.05), axis(i, 'pos', 'z', t('height'), 0.05), axis(i, 'rot', 'z', t('turn'), 1),
      ['screen', 'stage', 'crowd'].includes(kind) ? null : axis(i, 'rot', 'x', t('tilt'), 1)),
    h('p', { class: 'note' }, t('fine_help')))
}
function partsView() {
  const d = C.draft
  return [
    h('div', { class: 'wrap' }, list(C.kinds).map((k) => h('button', { class: 'pill', disabled: !room(k), onclick: () => addPart(fresh(k)) }, `+ ${t(`kind_${k}`)}`))),
    d.parts.length ? null : [h('p', { class: 'note' }, t('parts_none')), button('go', t('whole_stage'), wholeStage)],
    room('booth') ? h('div', { class: 'gap' }, h('p', { class: 'note' }, t('pick_note')), button('', t('pick'), () => addPart({ ...fresh('booth'), model: '' }, true))) : null,
    C.part !== null && d.parts[C.part] ? partForm(C.part) : null,
    d.parts.map((p, i) => h('button', { class: i === C.part ? 'item on' : 'item', onclick: () => choose(i === C.part ? null : i) }, h('span', { class: 'grow' }, `${i + 1} ${t(`kind_${p.kind}`)}`), h('small', {}, ['fire', 'crowd'].includes(p.kind) ? t(`${p.kind}_${p.model}`) : p.model || ''))),
  ]
}

/* who may play */
function whoView() {
  const d = C.draft
  const jobs = list(C.data.jobs)
  const flip = (key, text) => check(t(text), d[key], () => { d[key] = !d[key]; C.dirty = true; drawCreator() })
  const player = h('input', { type: 'number', min: 1, placeholder: t('player_id'), 'aria-label': t('player_id'), ...typing })
  return [
    h('div', { class: 'stack' }, flip('public', 'who_public'), flip('requests', 'who_requests'), flip('blip', 'who_blip')),
    d.public ? null : [
      h('h3', {}, t('who_jobs')),
      Object.entries(d.jobs).map(([name, grade]) => {
        const job = jobs.find((j) => j.name === name)
        return h('div', { class: 'row' }, h('span', { class: 'grow' }, job?.label || name),
          h('select', { 'aria-label': t('grade'), onchange: (e) => { d.jobs[name] = Number(e.target.value); C.dirty = true } }, list(job?.grades).map((g) => h('option', { value: String(g.grade), selected: g.grade === grade }, t('from_grade', g.label)))),
          iconButton('trash', t('remove'), () => { delete d.jobs[name]; C.dirty = true; drawCreator() }))
      }),
      h('select', { 'aria-label': t('add_job'), onchange: (e) => { if (e.target.value) { d.jobs[e.target.value] = 0; C.dirty = true; drawCreator() } } }, h('option', { value: '' }, t('add_job')), jobs.filter((j) => !(j.name in d.jobs)).map((j) => h('option', { value: j.name }, j.label))),
      h('h3', {}, t('who_characters')),
      d.citizens.map((c, i) => h('div', { class: 'row' }, h('span', { class: 'grow' }, C.names?.[c] ? `${C.names[c]} (${c})` : c), iconButton('trash', t('remove'), () => { d.citizens.splice(i, 1); C.dirty = true; drawCreator() }))),
      h('div', { class: 'line' }, player, button('', t('add_player'), async () => {
        const res = await work('ed_citizen', { player: Number(player.value) })
        if (!res) return
        C.names = { ...C.names, [res.citizen]: res.name }
        if (!d.citizens.includes(res.citizen)) d.citizens.push(res.citizen)
        C.dirty = true
        drawCreator()
      })),
      h('label', { class: 'field' }, h('span', {}, t('who_ace')), h('input', { type: 'text', maxLength: 60, value: d.ace, placeholder: 'group.vip', ...typing, oninput: (e) => { d.ace = e.target.value.trim(); C.dirty = true } })),
      h('p', { class: 'note' }, t('who_help')),
    ],
  ]
}

function formView() {
  const d = C.draft
  const tab = (name) => h('button', { class: 'tab', 'aria-pressed': String(C.tab === name), onclick: () => { C.tab = name; drawCreator() } }, t(`ed_${name}`))
  return [
    h('label', { class: 'field' }, h('span', {}, t('ed_label')), h('input', { type: 'text', maxLength: 50, value: d.label, ...typing, oninput: (e) => { d.label = e.target.value; C.dirty = true } })),
    h('nav', {}, tab('parts'), tab('who')),
    C.tab === 'parts' ? partsView() : whoView(),
  ]
}
/* places where the game itself has DJ equipment */
function placesView() {
  const all = list(C.data.places)
  if (!all.length) return null
  return [
    h('h3', {}, t('places')),
    h('p', { class: 'note' }, t('places_note')),
    all.some((p) => !p.on) ? h('div', { class: 'gap' }, check(t('who_public'), C.forAll, () => { C.forAll = !C.forAll; drawCreator() })) : null,
    all.map((p) => h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title' }, t(`place_${p.key}`)), h('small', {}, p.there ? `${p.metres} m` : `! ${t('place_missing', p.needs || '-')}`)),
      p.on ? h('span', { class: 'chip on' }, t('place_on')) : button(p.there ? 'go' : '', t('place_use'), async () => {
        if (!(await work('ed_ready', { key: p.key, public: C.forAll === true }))) return
        toast(t(C.forAll ? 'place_done' : 'place_done_staff'), true)
        setTimeout(toList, 300) // the station itself arrives a moment later
      }))),
  ]
}
function stationsView() {
  const all = list(C.data.stations).slice().sort((a, b) => a.metres - b.metres)
  return [
    button('go', t('ed_new'), () => edit(null)),
    all.length ? all.map((s) => h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title' }, s.label), h('small', {}, `${s.metres} m · ${t('parts_count', list(s.parts).length)}${s.playing ? ` · ♪ ${t('playing')}` : ''}`)),
      iconButton('pin', t('goto'), async () => { if (await work('ed_goto', { id: s.id })) post('close') }),
      s.metres > 100 ? iconButton('edit', t('err_edit_far'), () => toast(t('err_edit_far'))) : iconButton('edit', t('edit'), () => edit(s)),
      C.sure === s.id ? button('stop', t('sure'), async () => { if (await work('ed_remove', { id: s.id })) { toast(t('saved'), true); toList() } }) : iconButton('trash', t('remove'), () => { C.sure = s.id; drawCreator() }))) : h('p', { class: 'note' }, t('ed_none')),
    placesView(),
  ]
}
function drawCreator() {
  if (!C.open) return
  const scroll = creator.querySelector('.view')?.scrollTop || 0
  creator.replaceChildren(
    h('header', { class: 'head' }, C.draft ? iconButton('back', t('back'), () => { if (C.dirty && C.sure !== 'back') { C.sure = 'back'; toast(t('unsaved')) } else toList() }) : h('span', { class: 'logo' }, icon('disc')),
      h('h2', { class: 'grow' }, C.draft ? C.draft.label || t('ed_new') : t('ed_title')), iconButton('close', t('close'), () => { if (C.draft && C.dirty && C.sure !== 'close') { C.sure = 'close'; toast(t('unsaved')) } else post('close') })),
    h('div', { class: 'view' }, C.draft ? formView() : stationsView()),
    C.draft ? h('footer', {}, button('go wide', t('save'), save)) : '')
  creator.querySelector('.view').scrollTop = scroll
}
window.addEventListener('message', ({ data }) => {
  if (data.action === 'creator') {
    Object.assign(C, { open: true, data: data.data, models: data.models, sizes: data.sizes, kinds: data.kinds, limits: data.limits, presets: data.presets, draft: null, part: null, sure: null, busy: false })
    creator.hidden = false
    drawCreator()
  }
  if (data.action === 'close') { C.open = false; C.draft = null; creator.hidden = true }
})

// The nightclubs of players: the page at the door, and the owner's and the team's page in the office.
const K = { open: false, tab: 'club', club: {}, sure: null, busy: false, pick: {}, role: {} }
const club = el('club')
const door = el('clubdoor')
const cash = (n) => Number(n || 0).toLocaleString('en-US')
const fact = (label, value) => h('div', { class: 'row' }, h('span', { class: 'grow' }, label), h('b', {}, value))
const meter = (value, max, label) => h('div', { class: 'meter', role: 'meter', 'aria-label': label, 'aria-valuenow': String(value), 'aria-valuemin': '0', 'aria-valuemax': String(max) }, h('i', { style: `width:${Math.min(100, Math.max(0, (value / max) * 100))}%` }))
// A button that spends or gives away something wants a second press.
const twice = (id, cls, text, run, extra = {}) => button(cls, K.sure === id ? t('sure') : text, () => { if (K.sure !== id) { K.sure = id; return drawClub() } K.sure = null; run() }, extra)

async function act(what, a, b) {
  if (K.busy) return
  K.busy = true
  const res = await post('club', { what, a, b })
  K.busy = false
  K.sure = null
  if (!res.ok) { complain(res); return drawClub() }
  if (res.closed) return post('close')
  if (!K.open) return
  K.club = res
  K.pick = {}
  if (res.msg) toast(t(res.msg, ...list(res.args)), true)
  drawClub()
  return true
}

const CLUB_TABS = {
  club: ['disc', null], djs: ['play', 'boss'], looks: ['brush', 'owner'], upgrades: ['up', 'owner'], team: ['plus', 'owner'], guests: ['list', null], log: ['search', 'boss'],
}
const boss = () => K.club.role === 'owner' || K.club.role === 'manager'
const sees = (need) => !need || (need === 'boss' ? boss() : K.club.role === 'owner')

function amount(id, label, max, value) {
  return h('label', { class: 'field grow' }, h('span', {}, label), h('input', { type: 'number', id, min: 0, max, step: 1, value: value ?? '', ...typing }))
}
const CLUB_VIEWS = {
  club() {
    const c = K.club
    const p = c.posters
    return [
      c.trouble && h('p', { class: 'note bad' }, t('trouble_new')),
      h('div', { class: 'cards' },
        h('div', { class: 'card' }, h('div', { class: 'line' }, h('h3', { class: 'grow' }, t('door_popularity')), h('b', {}, `${c.popularity} / 100`)), meter(c.popularity, 100, t('door_popularity')),
          h('p', { class: 'note' }, t('club_income_text', cash(c.income), c.minutes))),
        h('div', { class: 'card' }, h('div', { class: 'line' }, h('h3', { class: 'grow' }, t('club_state')), h('span', { class: c.open ? 'chip on' : 'chip' }, t(c.open ? 'st_open' : 'st_closed'))),
          h('p', { class: 'note' }, t('club_state_text')), boss() && button(c.open ? '' : 'go', t(c.open ? 'act_close' : 'act_open'), () => act('club_open', !c.open))),
        boss() && h('div', { class: 'card' }, h('div', { class: 'line' }, h('h3', { class: 'grow' }, t('club_safe')), h('b', {}, t('club_safe_text', cash(c.safe), cash(c.safeSize)))), meter(c.safe, c.safeSize, t('club_safe')),
          c.role === 'owner' && h('div', { class: 'line end' }, amount('take', t('club_amount'), c.safe, c.safe), button('go', t('club_takeout'), () => act('club_withdraw', Number(el('take').value)), { disabled: c.safe < 1 }))),
        boss() && h('div', { class: 'card' }, h('h3', {}, t('door_fee')), h('div', { class: 'line end' }, amount('fee', t('club_fee_note', cash(c.maxFee)), c.maxFee, c.fee), button('', t('save'), () => act('club_fee', Number(el('fee').value))))),
        h('div', { class: 'card' }, h('h3', {}, t('posters')), h('p', { class: 'note' }, t('posters_text', p.stops, p.gain), p.pay > 0 && ` ${t('posters_pay', p.pay)}`),
          p.busy ? h('p', { class: 'note' }, t('err_run')) : button('', p.wait > 0 ? t('posters_wait', p.wait) : t('posters_start'), async () => { if (await act('club_posters')) post('close') }, { disabled: p.wait > 0 })),
        c.role === 'owner' && h('div', { class: 'card' }, h('h3', {}, t('club_sell')), h('p', { class: 'note' }, t('club_sell_text', cash(c.sell))), twice('sell', 'stop', t('club_sell'), () => act('club_sell')))),
    ]
  },
  djs() {
    const c = K.club
    return [h('p', { class: 'note' }, t('dj_text', c.djHours, c.djGain, c.djIncome)), h('p', { class: 'note' }, t('dj_text2')),
      list(c.residents).map((d) => h('div', { class: 'row' }, h('span', { class: 'grow title' }, d.name),
        c.dj === d.id ? h('span', { class: 'chip on' }, t('dj_now', c.djLeft)) : button('go', t('dj_book', cash(d.price)), () => act('club_book', d.id), { disabled: !!c.dj })))]
  },
  looks() {
    const c = K.club
    const names = (kind, n) => (kind === 'sign' ? list(c.signs)[n - 1] : kind === 'rig' ? t(`rig_${n}`) : kind === 'ice' ? t(`ice_${n}`) : t('look_n', n))
    return [h('p', { class: 'note' }, t('look_text')), h('div', { class: 'cards' }, list(c.lookList).map((l) => {
      const now = c.looks[l.id]
      const picked = K.pick[l.id] ?? now
      const set = (n) => { K.pick[l.id] = Number(n); drawClub() }
      return h('div', { class: 'card' }, h('h3', {}, t(`look_${l.id}`)),
        l.id === 'sign' ? choice(t('look_now', names('sign', now)), picked, list(c.signs).map((s, i) => [i + 1, s]), set)
          : h('div', { class: 'wrap' }, Array.from({ length: l.count }, (_, i) => h('button', { class: 'pill', 'aria-pressed': String(picked === i + 1), onclick: () => set(i + 1) }, names(l.id, i + 1), now === i + 1 ? ' ✓' : ''))),
        picked !== now && button('go', t('look_buy', cash(l.price)), () => act('club_look', l.id, picked)))
    }))]
  },
  upgrades() {
    return [h('div', { class: 'stack' }, list(K.club.upgrades).map((u) => h('div', { class: 'card' }, h('div', { class: 'line' }, h('h3', { class: 'grow' }, t(`up_${u.id}`)), h('b', {}, t('up_level', u.level, u.max))), meter(u.level, u.max, t(`up_${u.id}`)),
      h('p', { class: 'note' }, t(`up_${u.id}_text`, u.add)), u.price ? twice(`up_${u.id}`, 'go', t('up_buy', cash(u.price)), () => act('club_upgrade', u.id)) : h('span', { class: 'chip on' }, t('up_done')))))]
  },
  team() {
    const c = K.club
    const free = list(c.guests).filter((g) => !g.me && !g.role)
    return [h('h3', {}, t('team_now', list(c.staff).length, c.places)),
      list(c.staff).length ? list(c.staff).map((s) => h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title' }, s.name), h('small', {}, t(`role_${s.role}`))), twice(`fire${s.citizenid}`, 'stop', t('remove'), () => act('club_fire', s.citizenid)))) : h('p', { class: 'note' }, t('team_none')),
      h('h3', {}, t('team_hire')), h('p', { class: 'note' }, t('team_text')),
      free.length ? free.map((g) => h('div', { class: 'row' }, h('span', { class: 'grow title' }, g.name),
        h('select', { 'aria-label': t('team_role'), onchange: (e) => { K.role[g.id] = e.target.value } }, ['dj', 'bouncer', 'manager'].map((r) => h('option', { value: r, selected: (K.role[g.id] || 'dj') === r }, t(`role_${r}`)))),
        button('go', t('team_hire'), () => act('club_hire', g.id, K.role[g.id] || 'dj')))) : h('p', { class: 'note' }, t('guests_none')),
      ['manager', 'dj', 'bouncer'].map((r) => h('p', { class: 'note' }, h('b', {}, t(`role_${r}`)), `: ${t(`role_${r}_text`)}`))]
  },
  guests() {
    const c = K.club
    const may = c.role !== 'dj'
    return [h('div', { class: 'line' }, h('h3', { class: 'grow' }, t('guests_now', list(c.guests).length)), button('', t('guests_refresh'), () => act('club_panel'))),
      list(c.guests).map((g) => h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title' }, g.name), g.role && h('small', {}, t(`role_${g.role}`))),
        may && !g.me && !g.role && twice(`out${g.id}`, 'stop', t('trouble_throw'), () => act('club_eject', g.id))))]
  },
  log() {
    const rows = list(K.club.log)
    return [rows.length ? rows.map((r) => h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title' }, t(`log_${r.kind}`)), h('small', {}, r.name)), h('span', {}, r.kind === 'posters' ? `${r.amount}×` : `$${cash(r.amount)}`), h('small', {}, new Date(r.created * 1000).toLocaleString()))) : h('p', { class: 'note' }, t('log_none'))]
  },
}
function drawClub() {
  if (!K.open) return
  const c = K.club
  if (!sees(CLUB_TABS[K.tab][1])) K.tab = 'club'
  const scroll = club.querySelector('.view')?.scrollTop || 0
  club.replaceChildren(
    h('header', { class: 'head' }, h('span', { class: 'logo' }, icon('disc')), h('div', { class: 'grow' }, h('h2', {}, c.label), h('small', {}, `${c.area} · ${t(`role_${c.role}`)}`)), iconButton('close', t('close'), () => post('close'))),
    h('nav', {}, Object.entries(CLUB_TABS).filter(([, x]) => sees(x[1])).map(([id, [pic]]) => h('button', { class: 'tab', 'aria-pressed': String(K.tab === id), onclick: () => { K.tab = id; K.sure = null; drawClub(); club.querySelector('.view').scrollTop = 0 } }, icon(pic), t(`tab_${id}`)))),
    h('div', { class: 'view' }, CLUB_VIEWS[K.tab]()))
  club.querySelector('.view').scrollTop = scroll
}

function drawDoor(c) {
  let sure = false
  const go = async (what, a, b) => {
    b.disabled = true
    const res = await post('clubdoor', { what, a })
    b.disabled = false
    if (!res.ok) complain(res)
  }
  const buy = h('button', { class: 'btn go wide', onclick: () => { if (!sure) { sure = true; buy.textContent = t('sure') } else go('buy', c.price, buy) } }, t('door_buy', cash(c.price)))
  const enter = h('button', { class: 'btn go wide', onclick: () => go('enter', c.fee, enter), disabled: !c.may || !!c.barred }, c.fee > 0 ? t('door_pay', cash(c.fee)) : t('door_enter'))
  door.replaceChildren(
    h('header', { class: 'head' }, h('span', { class: 'logo' }, icon('disc')), h('div', { class: 'grow' }, h('h2', {}, c.price ? t('club_for_sale') : c.label), h('small', {}, c.area)), !c.price && h('span', { class: c.open ? 'chip on' : 'chip' }, t(c.open ? 'st_open' : 'st_closed')), iconButton('close', t('close'), () => post('close'))),
    h('div', { class: 'view' }, c.price
      ? [fact(t('door_price'), `$${cash(c.price)}`), fact(t('door_income'), t('door_income_text', cash(c.least), cash(c.most), c.minutes)), h('p', { class: 'note' }, t('door_note', c.back))]
      : [c.barred && h('p', { class: 'note bad' }, t('err_barred', c.barred)), fact(t('door_owner'), c.owner), c.dj && fact(t('door_dj'), c.dj), fact(t('door_guests'), c.guests), fact(t('door_fee'), c.fee > 0 ? `$${cash(c.fee)}` : t('door_free')),
          h('div', { class: 'card' }, h('div', { class: 'line' }, h('span', { class: 'grow' }, t('door_popularity')), h('b', {}, `${c.popularity} / 100`)), meter(c.popularity, 100, t('door_popularity')))]),
    h('footer', {}, c.price ? buy : enter))
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'club') {
    Object.assign(K, { open: true, tab: 'club', club: data.club, sure: null, busy: false, pick: {}, role: {} })
    club.hidden = false
    drawClub()
  }
  if (data.action === 'clubdoor') {
    door.hidden = false
    drawDoor(data.club)
  }
  if (data.action === 'close') { K.open = false; club.hidden = door.hidden = true }
})
window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !(club.hidden && door.hidden)) post('close') })

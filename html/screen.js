// The page behind the screens: plays the song of one station and is drawn on its screens. It only follows orders from client/sound.lua,
// which repeats them every second, and reports the length, the end and errors of a song.
const RES = new URLSearchParams(location.search).get('res') || 'rsg-nightclubs'
const media = document.getElementById('media')
const card = document.getElementById('card')
const bars = document.getElementById('bars')
const S = { station: null, song: null, player: null, volume: 0, pan: 0, wall: false, seekAt: 0, told: {}, words: {} }

const report = (what, value) => {
  const key = `${S.song?.token} ${what}`
  if (!S.song || Date.now() - (S.told[key] || 0) < 6000) return
  S.told = { [key]: Date.now() }
  fetch(`https://${RES}/report`, { method: 'POST', body: JSON.stringify({ station: S.station, token: S.song.token, what, value }) }).catch(() => {})
}

/* sound: song -> muffle -> left and right -> volume */
let ac, muffle, side, master, meter
function audio() {
  if (!ac) {
    ac = new AudioContext()
    muffle = ac.createBiquadFilter()
    muffle.type = 'lowpass'
    muffle.frequency.value = 20000
    side = ac.createStereoPanner()
    master = ac.createGain()
    master.gain.value = 0
    meter = ac.createAnalyser()
    meter.fftSize = 128
    muffle.connect(side).connect(master).connect(ac.destination)
  }
  if (ac.state === 'suspended') ac.resume()
  return ac
}
function applyVolume() {
  if (ac) {
    const t = ac.currentTime
    master.gain.setTargetAtTime(S.volume, t, 0.08)
    side.pan.setTargetAtTime(S.pan, t, 0.1)
    muffle.frequency.setTargetAtTime(S.wall ? 650 : 20000, t, 0.15)
  }
  S.player?.volume()
}

/* players: { volume, time, seek, pause, play, paused, end, picture } */
function filePlayer(song) {
  const el = document.createElement('video')
  el.playsInline = true
  el.preload = 'auto'
  let node
  if (song.kind === 'file') { // files of this server can go through the mixer; other hosts would come out silent
    const ctx = audio()
    node = ctx.createMediaElementSource(el)
    node.connect(muffle)
    node.connect(meter)
    el.src = `media/${encodeURIComponent(song.ref)}`
  } else el.src = song.ref
  let gone = false, whole = null
  const reach = (t) => { for (let i = 0; i < el.seekable.length; i++) if (t >= el.seekable.start(i) && t <= el.seekable.end(i)) return true; return false }
  const self = {
    ready: false, picture: false,
    volume: () => { if (!node) el.volume = Math.min(1, Math.max(0, S.volume)) },
    time: () => el.currentTime, seek: (t) => { if (reach(t)) el.currentTime = t },
    pause: () => el.pause(), play: () => { el.play().catch(() => {}) }, paused: () => el.paused, ended: () => el.ended,
    end: () => { gone = true; if (whole && whole !== 'loading') URL.revokeObjectURL(whole); el.onerror = el.onended = null; el.pause(); node?.disconnect(); el.removeAttribute('src'); el.load(); el.remove() },
  }
  el.onloadedmetadata = async () => {
    // The game may serve files without jumping to a position. Then the whole file is loaded, so that everybody hears the same second.
    if (song.kind === 'file' && !whole && Number.isFinite(el.duration) && !reach(el.duration - 0.5)) {
      whole = 'loading'
      const blob = await fetch(el.src).then((r) => r.blob()).catch(() => null)
      if (gone) return
      whole = blob && URL.createObjectURL(blob)
      if (whole) { el.src = whole; return }
    }
    self.ready = true
    self.picture = el.videoWidth > 0
    if (Number.isFinite(el.duration)) report('length', Math.ceil(el.duration))
    face()
    follow()
  }
  el.onended = () => report('ended')
  el.onerror = () => { self.broken = el.error?.message || `error ${el.error?.code}`; report('failed', self.broken) }
  self.length = () => (Number.isFinite(el.duration) ? Math.ceil(el.duration) : 0)
  media.append(el)
  self.volume()
  return self
}

let api
function youtube() {
  api = api || new Promise((done, fail) => {
    window.onYouTubeIframeAPIReady = done
    const script = document.createElement('script')
    script.src = 'https://www.youtube.com/iframe_api'
    script.onerror = () => { api = null; script.remove(); fail(new Error('youtube.com cannot be reached')) }
    document.head.append(script)
  })
  return api
}
function youtubePlayer(song) {
  const box = document.createElement('div')
  media.append(box)
  let yt, gone = false
  const self = {
    ready: false, picture: true,
    volume: () => { if (self.ready) yt.setVolume(Math.round(S.volume * 100)) },
    time: () => yt.getCurrentTime() || 0, seek: (t) => yt.seekTo(t, true),
    pause: () => yt.pauseVideo(), play: () => yt.playVideo(), paused: () => yt.getPlayerState() === 2 || yt.getPlayerState() === 5 || yt.getPlayerState() === -1, ended: () => yt.getPlayerState() === 0,
    length: () => (self.ready ? Math.ceil(yt.getDuration() || 0) : 0),
    end: () => { gone = true; try { yt?.destroy() } catch { /* was not loaded yet */ } media.replaceChildren() },
  }
  const fail = (why) => { if (!gone) { self.broken = why; report('failed', why) } }
  youtube().then(() => {
    if (gone) return
    yt = new YT.Player(box, {
      width: '100%', height: '100%', videoId: song.ref,
      playerVars: { autoplay: 1, controls: 0, disablekb: 1, fs: 0, iv_load_policy: 3, rel: 0, playsinline: 1, origin: location.origin, start: Math.floor(song.at || 0) },
      events: {
        onReady: () => { if (!gone) { self.ready = true; yt.unMute(); self.volume(); follow() } },
        onStateChange: ({ data }) => { if (gone) return; if (data === 1 && self.length()) report('length', self.length()); if (data === 0) report('ended') },
        onError: ({ data }) => fail(`YouTube error ${data}`),
      },
    })
  }, (e) => fail(e.message))
  return self
}

/* what is to be seen */
function face() {
  const p = S.player
  const song = S.song
  card.hidden = !!(song && p?.picture && S.video)
  document.getElementById('title').textContent = song ? song.title : S.label || ''
  document.getElementById('by').textContent = song ? (S.words.by || '%s').replace('%s', () => song.by || '') : S.words.idle || ''
}

// Brings the player to where the song should be.
function follow() {
  const p = S.player
  const song = S.song
  if (!p || !song) return
  if (p.broken) return report('failed', p.broken)
  if (!p.ready) return
  if (!song.len && p.length()) report('length', p.length())
  if (song.paused) { if (!p.paused()) p.pause(); return }
  if (p.ended()) { if (!song.len) report('ended'); return }
  const want = song.at + (Date.now() - song.got) / 1000
  if (p.length() && want >= p.length()) return
  const off = Math.abs(p.time() - want)
  const since = Date.now() - S.seekAt
  if (off > 0.8 && since > 4000 || off > 6 && since > 1500) {
    S.seekAt = Date.now()
    p.seek(want)
  }
  if (p.paused()) p.play()
}

function stop() {
  S.player?.end()
  S.player = S.song = null
  S.seekAt = 0
}

const orders = {
  state(m) {
    Object.assign(S, { label: m.label, video: m.video, words: m.words || {}, calm: m.calm })
    if (m.station !== S.station || m.song?.token !== S.song?.token) {
      stop()
      S.station = m.station
      if (m.song) {
        S.song = { ...m.song, got: Date.now() }
        S.player = m.song.kind === 'mix' ? null : m.song.kind === 'youtube' ? youtubePlayer(m.song) : filePlayer(m.song)
      }
    } else if (m.song) S.song = { ...m.song, got: Date.now() }
    follow()
    face()
  },
  volume(m) { Object.assign(S, { volume: m.v, pan: m.pan, wall: m.wall }); applyVolume() },
  sound(m) {
    const ctx = audio()
    applyVolume()
    const out = ctx.createGain()
    out.gain.value = m.v
    out.connect(side)
    if (m.name.startsWith(':')) return SOUNDS[m.name.slice(1)]?.(ctx, out, ctx.currentTime + 0.05)
    const el = new Audio(`sounds/${encodeURIComponent(m.name)}`)
    ctx.createMediaElementSource(el).connect(out)
    el.play().catch(() => {})
  },
  stop() { stop(); S.station = null; S.label = ''; S.volume = 0; applyVolume(); face() },
}
window.addEventListener('message', ({ data }) => {
  let m = data
  if (typeof m === 'string') { try { m = JSON.parse(m) } catch { return } }
  if (m && Object.hasOwn(orders, m.a)) orders[m.a](m)
})

/* how wild a file is right now, for the crowd: the last seconds next to the loudest part so far */
const feel = { token: null, peak: 0, now: 0, since: 0 }
const bins = new Uint8Array(64)
let told = 0
setInterval(() => {
  if (S.song?.kind !== 'file' || !meter || !S.player?.ready || S.song.paused) return
  if (feel.token !== S.song.token) Object.assign(feel, { token: S.song.token, peak: 0, now: 0, since: Date.now() })
  meter.getByteFrequencyData(bins)
  const loud = bins.reduce((sum, x) => sum + x, 0) / bins.length
  feel.now += (loud - feel.now) * 0.05
  feel.peak = Math.max(feel.peak * 0.9998, feel.now)
  if (Date.now() - told < 3000 || Date.now() - feel.since < 8000) return
  told = Date.now()
  const share = feel.peak ? feel.now / feel.peak : 0
  fetch(`https://${RES}/energy`, { method: 'POST', body: JSON.stringify({ station: S.station, token: feel.token, v: share > 0.9 ? 3 : share > 0.65 ? 2 : 1 }) }).catch(() => {})
}, 100)

/* moving bars for songs without a video; real ones for files, a quiet wave otherwise */
const pen = bars.getContext('2d')
const levels = new Uint8Array(64)
setInterval(() => {
  if (card.hidden || !S.station || !S.video) return
  const n = 40
  const real = S.song?.kind === 'file' && meter && !S.song.paused
  if (real) meter.getByteFrequencyData(levels)
  pen.clearRect(0, 0, bars.width, bars.height)
  for (let i = 0; i < n; i++) {
    const v = real ? levels[i + 1] / 255 : S.song && !S.song.paused ? 0.3 + 0.2 * Math.sin(Date.now() / 420 + i * 0.5) : 0.06
    pen.fillStyle = i % 2 ? '#60a5fa' : '#fb923c'
    pen.fillRect(i * (bars.width / n) + 2, bars.height * (1 - v), bars.width / n - 4, bars.height * v)
  }
}, 50)

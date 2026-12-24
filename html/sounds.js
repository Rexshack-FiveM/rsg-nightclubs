// The built-in soundboard. Every sound is made here, so there are no sound files. Each takes the audio context, where to send the
// sound, and the start time.
const SOUNDS = (() => {
  const noise = (ac, seconds) => {
    const buffer = ac.createBuffer(1, Math.ceil(ac.sampleRate * seconds), ac.sampleRate)
    const data = buffer.getChannelData(0)
    for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1
    const source = ac.createBufferSource()
    source.buffer = buffer
    return source
  }
  const gain = (ac, out, points) => {
    const g = ac.createGain()
    points.forEach(([t, v], i) => (i ? g.gain.linearRampToValueAtTime(v, t) : g.gain.setValueAtTime(v, t)))
    g.connect(out)
    return g
  }
  const filter = (ac, out, type, frequency, q = 1) => {
    const f = ac.createBiquadFilter()
    f.type = type
    f.frequency.value = frequency
    f.Q.value = q
    f.connect(out)
    return f
  }
  const tone = (ac, out, type, from, to, t, length) => {
    const o = ac.createOscillator()
    o.type = type
    o.frequency.setValueAtTime(from, t)
    if (to !== from) o.frequency.exponentialRampToValueAtTime(to, t + length)
    o.connect(out)
    o.start(t)
    o.stop(t + length)
    return o
  }
  const burst = (ac, out, t, length, type, frequency, loud, q) => {
    const g = gain(ac, out, [[t, loud], [t + length, 0]])
    const n = noise(ac, length)
    n.connect(filter(ac, g, type, frequency, q))
    n.start(t)
  }
  return {
    airhorn: (ac, out, t) => {
      for (const [at, length] of [[0, 0.16], [0.22, 0.16], [0.44, 0.9]]) {
        const g = gain(ac, filter(ac, out, 'lowpass', 3200), [[t + at, 0], [t + at + 0.02, 0.22], [t + at + length - 0.08, 0.2], [t + at + length, 0]])
        for (const f of [466, 470, 587, 698]) tone(ac, g, 'sawtooth', f * 0.97, f, t + at, length)
      }
    },
    applause: (ac, out, t) => {
      for (let i = 0; i < 260; i++) {
        const at = Math.random() * 3.2
        burst(ac, out, t + at, 0.03, 'bandpass', 900 + Math.random() * 1600, 0.35 * Math.min(1, (3.3 - at) / 1.4) * (0.4 + Math.random() * 0.6), 1.5)
      }
    },
    siren: (ac, out, t) => {
      const g = gain(ac, out, [[t, 0], [t + 0.05, 0.22], [t + 2.7, 0.22], [t + 3, 0]])
      const o = ac.createOscillator()
      o.type = 'square'
      o.frequency.setValueAtTime(500, t)
      for (let i = 0; i < 3; i++) {
        o.frequency.linearRampToValueAtTime(1100, t + i + 0.5)
        o.frequency.linearRampToValueAtTime(500, t + i + 1)
      }
      o.connect(filter(ac, g, 'lowpass', 2200))
      o.start(t)
      o.stop(t + 3)
    },
    drumroll: (ac, out, t) => {
      for (let i = 0; i < 46; i++) burst(ac, out, t + i * 0.045, 0.06, 'bandpass', 1700, 0.12 + (i / 46) * 0.5, 0.8)
      burst(ac, out, t + 2.1, 1.4, 'highpass', 4500, 0.6, 0.7)
      tone(ac, gain(ac, out, [[t + 2.1, 0.9], [t + 2.5, 0]]), 'sine', 140, 45, t + 2.1, 0.4)
    },
    scratch: (ac, out, t) => {
      for (const [at, from, to, length] of [[0, 400, 2600, 0.12], [0.14, 2400, 350, 0.14], [0.32, 500, 3000, 0.09], [0.42, 2600, 300, 0.2]]) {
        const g = gain(ac, out, [[t + at, 0.6], [t + at + length, 0]])
        const f = filter(ac, g, 'bandpass', from, 5)
        f.frequency.setValueAtTime(from, t + at)
        f.frequency.exponentialRampToValueAtTime(to, t + at + length)
        const n = noise(ac, length)
        n.connect(f)
        n.start(t + at)
        tone(ac, gain(ac, out, [[t + at, 0.12], [t + at + length, 0]]), 'sawtooth', from / 3, to / 3, t + at, length)
      }
    },
    laser: (ac, out, t) => {
      for (let i = 0; i < 4; i++) tone(ac, gain(ac, out, [[t + i * 0.17, 0.3], [t + i * 0.17 + 0.16, 0]]), 'square', 2400, 160, t + i * 0.17, 0.16)
    },
    riser: (ac, out, t) => {
      const g = gain(ac, out, [[t, 0], [t + 2.9, 0.5], [t + 3, 0]])
      const f = filter(ac, g, 'bandpass', 300, 2)
      f.frequency.setValueAtTime(300, t)
      f.frequency.exponentialRampToValueAtTime(8000, t + 3)
      const n = noise(ac, 3)
      n.connect(f)
      n.start(t)
      tone(ac, gain(ac, out, [[t, 0], [t + 2.9, 0.16], [t + 3, 0]]), 'sawtooth', 110, 880, t, 3)
    },
    drop: (ac, out, t) => {
      tone(ac, gain(ac, out, [[t, 1], [t + 1.6, 0]]), 'sine', 160, 28, t, 1.6)
      burst(ac, out, t, 0.5, 'lowpass', 900, 0.6, 0.7)
    },
    whistle: (ac, out, t) => {
      const g = gain(ac, out, [[t, 0], [t + 0.03, 0.25], [t + 0.7, 0.25], [t + 0.8, 0]])
      const o = tone(ac, g, 'sine', 2350, 2350, t, 0.8)
      const wobble = ac.createOscillator()
      const depth = ac.createGain()
      wobble.frequency.value = 34
      depth.gain.value = 130
      wobble.connect(depth).connect(o.frequency)
      wobble.start(t)
      wobble.stop(t + 0.8)
    },
    bell: (ac, out, t) => {
      for (const [f, v, s] of [[660, 0.4, 2.2], [1322, 0.22, 1.5], [1980, 0.12, 0.9], [2780, 0.07, 0.6]]) tone(ac, gain(ac, out, [[t, v], [t + s, 0]]), 'sine', f, f, t, s)
    },
  }
})()

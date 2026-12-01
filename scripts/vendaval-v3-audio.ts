import { writeFile } from 'node:fs/promises'
import { join } from 'node:path'

const folder = 'third-party/vendaval-v3/audio'
const rate = 24_000
const swing = Math.PI * 2
let seed = 19
const noise = () => {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0
  return seed / 2147483648 - 1
}
function wave(seconds: number, sample: (time: number) => number) {
  const frames = Math.floor(rate * seconds)
  const bytes = Buffer.alloc(44 + frames * 2)
  bytes.write('RIFF', 0)
  bytes.writeUInt32LE(bytes.length - 8, 4)
  bytes.write('WAVEfmt ', 8)
  bytes.writeUInt32LE(16, 16)
  bytes.writeUInt16LE(1, 20)
  bytes.writeUInt16LE(1, 22)
  bytes.writeUInt32LE(rate, 24)
  bytes.writeUInt32LE(rate * 2, 28)
  bytes.writeUInt16LE(2, 32)
  bytes.writeUInt16LE(16, 34)
  bytes.write('data', 36)
  bytes.writeUInt32LE(frames * 2, 40)
  for (let i = 0; i < frames; i++) {
    bytes.writeInt16LE(Math.round(Math.min(1, Math.max(-1, sample(i / rate))) * 32767), 44 + i * 2)
  }
  return bytes
}

let dust = 0
await writeFile(join(folder, 'asa-couro.wav'), wave(0.52, t => {
  dust = dust * 0.83 + noise() * 0.17
  const plume = Math.sin(Math.PI * Math.min(1, t / 0.52)) ** 2 * Math.exp(-t * 3.2)
  return plume * (dust * 1.35 + 0.095 * Math.sin(swing * (77 * t - 34 * t * t)))
}))

let breath = 0
await writeFile(join(folder, 'rugido-grave.wav'), wave(1.65, t => {
  breath = breath * 0.95 + noise() * 0.05
  const frequency = 57 * t - 10.8 * t * t + 0.19 * Math.sin(t * 13)
  const envelope = Math.min(t * 4, 1) * Math.exp(-t * 1.5) * Math.min(1, (1.65 - t) * 8)
  return envelope * (Math.sin(swing * frequency) * 0.27 + Math.sin(swing * (frequency * 2.04)) * 0.11
    + Math.sin(swing * (frequency * 3.1)) * 0.07 + 0.62 * breath)
}))

const voices = [55, 82.4069, 110, 130.813, 164.814, 196, 220]
const melody = [3, 5, 4, 6, 5, 3, 4, 2, 3, 4, 6, 5, 4, 2, 4, 3]
await writeFile(join(folder, 'santuario-das-correntes.wav'), wave(32, t => {
  const pulse = Math.min(1, t * 1.2, (32 - t) * 1.2)
  const motif = Math.floor(t / 2)
  const phase = t % 2
  const fundamental = voices[melody[motif]!]!
  const pluck = (Math.sin(swing * fundamental * phase) + 0.3 * Math.sin(swing * (2.003 * fundamental) * phase))
    * Math.min(1, phase * 12) * Math.exp(-phase * 2.6) * 0.095
  const drone = voices.slice(0, 3).reduce((sum, frequency, i) =>
    sum + (0.75 + 0.25 * Math.cos(swing * (i + 1) * t / 16)) *
      (Math.sin(swing * frequency * t) + 0.24 * Math.sin(swing * frequency * 2.01 * t)) * 0.041, 0)
  return pulse * (pluck + drone)
}))

// Energetic music for the trailer, synthesised (no licence needed).
// 120 BPM, A minor / F / C / G. Built around the cuts: intro 0-4, clips 4-38, feature list 38-46, end 46-50.
// Usage: node music.mjs  -> out/music.wav
import { writeFileSync, mkdirSync } from "node:fs";
import path from "node:path";

const here = import.meta.dirname;
const DURATION = 66, SR = 48000, N = Math.ceil(SR * DURATION);
const music = [new Float32Array(N), new Float32Array(N)];
const sfx = [new Float32Array(N), new Float32Array(N)];
const TAU = Math.PI * 2;
// Instruments and effects below are copied from the Subtitle Overlay promo (promo-video/audio.mjs).
// Deterministic noise, so every render sounds the same.
let seed = 12345;
const noise = () => ((seed = (seed * 1103515245 + 12345) >>> 0) / 2147483648) - 1;
const midi = (m) => 440 * Math.pow(2, (m - 69) / 12);

// Add a voice: fn(x, i) returns one sample at x seconds after the start.
function add(bus, t0, dur, fn, gain = 1, pan = 0) {
  const a = Math.round(t0 * SR), n = Math.round(dur * SR);
  const gl = gain * Math.cos((pan + 1) * Math.PI / 4), gr = gain * Math.sin((pan + 1) * Math.PI / 4);
  for (let i = 0; i < n; i++) {
    const j = a + i;
    if (j < 0 || j >= N) continue;
    const v = fn(i / SR, i);
    bus[0][j] += v * gl * Math.SQRT2;
    bus[1][j] += v * gr * Math.SQRT2;
  }
}
const lp = (fc) => { const a = 1 - Math.exp(-TAU * fc / SR); let y = 0; return (x) => (y += a * (x - y)); };
const hp = (fc) => { const f = lp(fc); return (x) => x - f(x); };

// ---------- instruments ----------
const kick = (t, g = 1, big = false) => {
  let ph = 0;
  add(music, t, big ? 1.2 : 0.45, (x) => {
    const f = 45 + 110 * Math.exp(-x * (big ? 22 : 35));
    ph += TAU * f / SR;
    return Math.sin(ph) * Math.exp(-x * (big ? 3.2 : 7.5)) * (x < 0.002 ? x / 0.002 : 1);
  }, 0.65 * g);
};
const hat = (t, g = 1, pan = 0.2) => { const h = hp(7000); add(music, t, 0.06, (x) => h(noise()) * Math.exp(-x * 70), 0.32 * g, pan); };
const clap = (t) => {
  const h = hp(1200), l = lp(5000);
  add(music, t, 0.25, (x) => l(h(noise())) * (Math.exp(-x * 22) + 0.6 * Math.exp(-Math.max(0, x - 0.012) * 40) * (x > 0.012)), 0.45, -0.1);
};
function bassNote(t, m, dur) {
  const f = midi(m), l = lp(420); let ph = 0;
  add(music, t, dur, (x) => {
    ph += f / SR; const saw = 2 * (ph % 1) - 1;
    const env = Math.min(1, x / 0.005) * Math.exp(-x * 3.5) * (x > dur - 0.02 ? (dur - x) / 0.02 : 1);
    return l(saw + 0.6 * Math.sin(TAU * ph)) * env;
  }, 0.42);
}
function pad(t, notes, dur, g = 1, fadeTail = 0.4) {
  notes.forEach((m, k) => {
    [-0.08, 0.08].forEach((det, d) => {
      const f = midi(m) * Math.pow(2, det / 12), l = lp(1400); let ph = (noise() + 1) / 2;
      add(music, t, dur, (x) => {
        ph += f / SR;
        const env = Math.min(1, x / 0.35) * Math.min(1, (dur - x) / fadeTail);
        return l(2 * (ph % 1) - 1) * env;
      }, 0.05 * g, (d ? 0.45 : -0.45) * (k % 2 ? 1 : 0.6));
    });
  });
}

// ---------- sound effects ----------
const tick = (t, f = 2300, g = 1) => {
  add(sfx, t, 0.03, (x) => (Math.sin(TAU * f * x) * Math.exp(-x * 600) + 0.6 * Math.sin(TAU * 380 * x) * Math.exp(-x * 220)), 0.28 * g);
};
const pop = (t, g = 1) => add(sfx, t, 0.12, (x) => Math.sin(TAU * (500 + 900 * Math.min(1, x / 0.05)) * x) * Math.exp(-x * 38), 0.35 * g);
const blip = (t) => { add(sfx, t, 0.1, (x) => Math.sin(TAU * 880 * x) * Math.exp(-x * 40), 0.25); add(sfx, t + 0.07, 0.12, (x) => Math.sin(TAU * 1760 * x) * Math.exp(-x * 40), 0.25); };
const mouse = (t) => { const h = hp(2000); add(sfx, t, 0.02, (x) => h(noise()) * Math.exp(-x * 500) + Math.sin(TAU * 1800 * x) * Math.exp(-x * 400) * 0.5, 0.4); };
const bell = (t) => [[1318.5, 1], [2637, 0.45], [3951, 0.2], [1975.5, 0.3]].forEach(([f, a]) => add(sfx, t, 2.2, (x) => Math.sin(TAU * f * x) * Math.exp(-x * 2.4) * Math.min(1, x / 0.002), 0.16 * a, 0.1));
const riser = (t, len) => {
  const l = lp(600); let ph = 0, fcS = 0;
  add(sfx, t, len, (x) => {
    const u = x / len, fc = 400 + 6000 * u * u;
    fcS += (1 - Math.exp(-TAU * fc / SR)) * (noise() - fcS);
    ph += (200 + 900 * u * u) / SR;
    return (fcS * 0.8 + 0.25 * Math.sin(TAU * ph)) * u * u;
  }, 0.4);
};
// The AI rewrite: a quick shimmer of high notes.
const sparkle = (t) => [88, 91, 93, 95, 98, 100].forEach((m, k) =>
  add(sfx, t + k * 0.045, 0.6, (x) => Math.sin(TAU * midi(m) * x) * Math.exp(-x * 8) * Math.min(1, x / 0.003), 0.1, k % 2 ? 0.4 : -0.4));
// A rating bar landing: a low drum hit.
const thud = (t) => {
  kick(t, 1.1);
  add(sfx, t, 0.4, (x) => Math.sin(TAU * (85 + 70 * Math.exp(-x * 25)) * x) * Math.exp(-x * 8), 0.45);
};
// 8/10: a rising A minor arpeggio.
const chordUp = (t) => [69, 72, 76, 81, 84].forEach((m, k) =>
  add(sfx, t + k * 0.06, 1.1, (x) => (Math.sin(TAU * midi(m) * x) + 0.3 * Math.sin(TAU * 2 * midi(m) * x)) * Math.exp(-x * 3.2) * Math.min(1, x / 0.004), 0.11, (k - 2) * 0.2));
const impact = (t) => {
  kick(t, 1.2, true);
  const l = lp(2500);
  add(sfx, t, 1.6, (x) => l(noise()) * Math.exp(-x * 2.6), 0.32);
};

// ---------- more instruments for the other styles ----------
// Piano: a few harmonics, each fading at its own speed, a soft hammer at the start.
function piano(t, m, dur, g = 1, pan = 0) {
  const f = midi(m);
  add(music, t, dur + 0.6, (x) => {
    let v = 0;
    for (let h = 1; h <= 6; h++) v += Math.sin(TAU * f * h * x * (1 + 0.0004 * h * h)) * Math.exp(-x * (1.2 + h * 0.9)) / Math.pow(h, 1.4);
    const rel = x > dur ? Math.exp(-(x - dur) * 9) : 1;
    return v * Math.min(1, x / 0.004) * rel;
  }, 0.09 * g, pan);
}
// Electric piano: a bell-like FM tone that softens as it rings.
function epiano(t, m, dur, g = 1, pan = 0) {
  const f = midi(m);
  add(music, t, dur + 0.4, (x) => {
    const idx = 1.6 * Math.exp(-x * 5);
    const rel = x > dur ? Math.exp(-(x - dur) * 10) : 1;
    return Math.sin(TAU * f * x + idx * Math.sin(TAU * f * x)) * Math.exp(-x * 1.4) * Math.min(1, x / 0.003) * rel;
  }, 0.08 * g, pan);
}
// Marimba: a wooden hit, the fourth harmonic gone almost at once.
function marimba(t, m, g = 1, pan = 0) {
  const f = midi(m);
  add(music, t, 0.7, (x) => (Math.sin(TAU * f * x) + 0.35 * Math.sin(TAU * 4 * f * x) * Math.exp(-x * 40)) * Math.exp(-x * 7) * Math.min(1, x / 0.002), 0.16 * g, pan);
}
// A plucked string (Karplus-Strong).
function pluck(t, m, g = 1, pan = 0, damp = 0.996) {
  const p = Math.round(SR / midi(m)), buf = Float32Array.from({ length: p }, () => noise());
  let k = 0;
  add(music, t, 1.6, () => { const a = buf[k % p], b = buf[(k + 1) % p]; buf[k % p] = damp * 0.5 * (a + b); k++; return a; }, 0.12 * g, pan);
}
// A short, filtered saw note for the arpeggio.
function sawNote(t, m, dur, g = 1, pan = 0, fc = 1800) {
  const f = midi(m), l = lp(fc); let ph = 0;
  add(music, t, dur, (x) => { ph += f / SR; return l(2 * (ph % 1) - 1) * Math.exp(-x * 6) * Math.min(1, x / 0.003) * Math.min(1, (dur - x) / 0.01); }, 0.1 * g, pan);
}
const subNote = (t, m, dur, g = 1) => add(music, t, dur, (x) => Math.sin(TAU * midi(m) * x) * Math.min(1, x / 0.01) * Math.min(1, (dur - x) / 0.05), 0.32 * g);
const shaker = (t, g = 1) => { const h = hp(5000); add(music, t, 0.08, (x) => h(noise()) * Math.sin(Math.PI * Math.min(1, x / 0.08)), 0.14 * g, 0.3); };
const snare = (t, g = 1) => { const h = hp(900), l = lp(6000); add(music, t, 0.22, (x) => (l(h(noise())) * Math.exp(-x * 18) + 0.4 * Math.sin(TAU * 190 * x) * Math.exp(-x * 30)), 0.32 * g, -0.05); };


// ---------- arrangement ----------
const B = 0.5, BAR = 2;
const CUTS = [8, 15, 21, 28, 33, 39, 41.8, 47];   // cuts between the clips
const CLICKS = [4.32, 11.2, 16.2, 24.97, 29.01, 30.69, 33.70, 36.34, 42.6, 44.3, 45.6, 48.8, 50.3];  // the cursor's clicks (clips.html CLICKS + 4 s)
const CHORDS = [[45, [57, 60, 64, 69]], [41, [57, 60, 65, 69]], [48, [55, 60, 64, 67]], [43, [55, 59, 62, 67]]];
const DROP = 4, GRID = 54, END = 62;
const brk = (t) => t >= GRID - B && t < GRID;    // one silent beat right before the feature list

for (let bar = 0; bar * BAR < END; bar++) {
  const t0 = bar * BAR, [root, notes] = CHORDS[bar % 4];
  const hot = t0 >= GRID;                         // the feature list goes a notch higher
  pad(t0, notes, BAR + 0.05, t0 < DROP ? 1.2 : hot ? 1.0 : 0.75);
  if (t0 < DROP) {                                // intro: pad and a slow arpeggio only
    for (let x = 0; x < 8; x++) pluck(t0 + x * B / 2, notes[x % 4] + 12, 0.7, x % 2 ? 0.35 : -0.35);
    continue;
  }
  for (let x = 0; x < 16; x++) {                  // sixteenth-note saw bass
    const t = t0 + x * B / 4; if (brk(t)) continue;
    sawNote(t, root - 12 + (x % 4 === 2 ? 12 : 0), B / 4 - 0.01, x % 4 === 0 ? 1.25 : 0.85, 0, 700 + (hot ? 1800 : 1100 * Math.min(1, (t - DROP) / 20)));
    if ((t >= 15 || hot) && x % 2 === 1) sawNote(t, notes[(x >> 1) % 4] + 12, B / 4, hot ? 0.6 : 0.42, x % 4 === 1 ? -0.4 : 0.4, hot ? 4200 : 3000);
  }
  for (let b = 0; b < 4; b++) {
    const t = t0 + b * B; if (brk(t)) continue;
    kick(t, 1.1);
    if (t >= 8 && b % 2 === 1) clap(t);
    hat(t + B / 2, 1.1, 0.25);
    if (t >= 21 || hot) { hat(t + B / 4, 0.55, -0.25); hat(t + 3 * B / 4, 0.55, -0.25); }
    if (hot) shaker(t + B / 4, 0.8);
  }
}
// Fills and accents.
riser(2.2, DROP - 2.2); impact(DROP);
for (const c of CUTS) { kick(c, 0.6); add(sfx, c, 0.5, ((l) => (x) => l(noise()) * Math.exp(-x * 7))(hp(3000)), 0.18, 0.2); }
riser(GRID - 2.5, 2.5); impact(GRID);
for (let k = 0; k < 4; k++) snare(GRID - 1 - B + k * B / 4, 0.5 + k * 0.15);   // snare roll into the break
impact(END);
pad(END, [48, 55, 60, 64, 67, 71], DURATION - END, 1.4, 3.0); bassNote(END, 36, 2.5);
[60, 64, 67, 71, 72].forEach((m, k) => pluck(END + 0.1 + k * 0.09, m + 12, 0.8, (k - 2) * 0.2));
for (const c of CLICKS) mouse(c);
pop(4.32 + 0.9);   // the file lands on IINA

// ---------- mix, soft limit, write 16-bit WAV ----------
const mix = [new Float32Array(N), new Float32Array(N)];
let peak = 0;
for (let c = 0; c < 2; c++) for (let i = 0; i < N; i++) {
  const x = i / SR, fade = Math.min(1, x / 0.02) * Math.min(1, (DURATION - x) / 1.2);
  mix[c][i] = Math.tanh((music[c][i] * 0.8 + sfx[c][i] * 0.9) * 1.15) * fade;
  peak = Math.max(peak, Math.abs(mix[c][i]));
}
const norm = 0.89 / peak, out = Buffer.alloc(44 + N * 4);
out.write("RIFF", 0); out.writeUInt32LE(36 + N * 4, 4); out.write("WAVE", 8);
out.write("fmt ", 12); out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(2, 22);
out.writeUInt32LE(SR, 24); out.writeUInt32LE(SR * 4, 28); out.writeUInt16LE(4, 32); out.writeUInt16LE(16, 34);
out.write("data", 36); out.writeUInt32LE(N * 4, 40);
for (let i = 0; i < N; i++) for (let c = 0; c < 2; c++) out.writeInt16LE(Math.round(Math.max(-1, Math.min(1, mix[c][i] * norm)) * 32767), 44 + (i * 2 + c) * 2);
mkdirSync(path.join(here, "out"), { recursive: true });
writeFileSync(path.join(here, "out", "music.wav"), out);
console.log("music.wav written, peak before normalising:", peak.toFixed(2));

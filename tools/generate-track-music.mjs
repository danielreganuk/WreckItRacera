import { spawnSync } from "node:child_process";
import { mkdirSync } from "node:fs";
import { fileURLToPath } from "node:url";

// Render the original race soundtrack. Run with Node and FFmpeg (with libvorbis).
// Pass the FFmpeg executable as the first argument if it isn't on PATH.
const ffmpeg = process.argv[2] ?? "ffmpeg";
const output = new URL("../audio/music/", import.meta.url);
mkdirSync(output, { recursive: true });
const rate = 32000;
const tau = 2 * Math.PI;

const major = [0, 4, 7, 11, 14];
const minor = [0, 3, 7, 10, 14];
const sus = [0, 5, 7, 10, 14];
const dominant = [0, 4, 7, 10, 14];
const chord = (root, tones) => [root, tones];

// Melody entries are [beat, chord tone, length in beats]. Higher tone indices
// extend the chord into the next octave. Each progression spans eight bars.
const scores = [
  {
    file: "track-space", title: "Orbital Drift", bpm: 96, key: 50,
    chords: [chord(0, minor), chord(-4, major), chord(3, major), chord(-2, sus),
      chord(5, minor), chord(-4, major), chord(0, minor), chord(-5, sus)],
    harmony: "pad", lead: "glass", groove: "float",
    motifs: [[[0.5, 4, 1.35], [2.5, 2, 1.0]], [[1, 3, 0.8], [2.5, 4, 0.9], [3.5, 5, 0.4]]],
  },
  {
    file: "track-tesco", title: "Late Night Checkout", bpm: 121, key: 51,
    chords: [chord(0, minor), chord(5, minor), chord(-2, dominant), chord(3, major),
      chord(-4, major), chord(5, minor), chord(-2, sus), chord(-2, dominant)],
    harmony: "keys", lead: "mallet", groove: "garage",
    motifs: [[[0.75, 2, 0.35], [1.5, 3, 0.24], [2.75, 4, 0.45]], [[0.5, 2, 0.3], [2, 1, 0.45], [3.25, 3, 0.32]]],
  },
  {
    file: "track-volcano", title: "Ember Run", bpm: 105, key: 48,
    chords: [chord(0, minor), chord(1, major), chord(0, minor), chord(-4, major),
      chord(3, minor), chord(1, major), chord(-2, minor), chord(-5, sus)],
    harmony: "strings", lead: "reed", groove: "tom",
    motifs: [[[0, 1, 0.65], [1.75, 2, 0.4], [2.5, 3, 1.0]], [[0.5, 2, 0.45], [1.25, 1, 0.9], [3, 0, 0.55]]],
  },
  {
    file: "track-neon-tokyo", title: "Afterglow Avenue", bpm: 114, key: 54,
    chords: [chord(0, minor), chord(-4, major), chord(3, major), chord(-2, dominant),
      chord(5, minor), chord(3, major), chord(-4, major), chord(-5, sus)],
    harmony: "pad", lead: "synth", groove: "pulse",
    motifs: [[[0, 2, 0.55], [1, 4, 0.35], [1.75, 3, 0.45], [3, 2, 0.5]], [[0.5, 4, 0.55], [1.75, 5, 0.6], [3.25, 3, 0.5]]],
  },
  {
    file: "track-egypt", title: "Stone and Sun", bpm: 95, key: 50,
    chords: [chord(0, [0, 3, 7, 11, 14]), chord(1, major), chord(0, minor), chord(-5, dominant),
      chord(-4, major), chord(5, minor), chord(1, major), chord(-5, dominant)],
    harmony: "pluck", lead: "twang", groove: "hand",
    motifs: [[[0, 0, 0.4], [0.5, 1, 0.35], [1.5, 3, 0.55], [3, 2, 0.55]], [[0.75, 2, 0.28], [1.25, 1, 0.45], [2.75, 0, 0.65]]],
  },
  {
    file: "track-candy", title: "Sugar Rush Shuffle", bpm: 110, key: 53,
    chords: [chord(0, major), chord(5, major), chord(2, minor), chord(7, dominant),
      chord(4, minor), chord(9, minor), chord(5, major), chord(7, sus)],
    harmony: "keys", lead: "mallet", groove: "shuffle",
    motifs: [[[0, 1, 0.3], [0.75, 2, 0.26], [1.5, 3, 0.32], [2.75, 4, 0.45]], [[0.5, 4, 0.32], [1.5, 2, 0.4], [3.25, 1, 0.3]]],
  },
  {
    file: "track-glacier", title: "Blue Ice", bpm: 84, key: 52,
    chords: [chord(0, minor), chord(-4, major), chord(-7, major), chord(-5, sus),
      chord(5, minor), chord(3, major), chord(-4, major), chord(-5, dominant)],
    harmony: "felt", lead: "glass", groove: "float",
    motifs: [[[0.75, 4, 1.3], [2.75, 3, 0.85]], [[0, 2, 1.55], [2.25, 4, 1.15]]],
  },
  {
    file: "track-jungle", title: "Canopy Relay", bpm: 108, key: 52,
    chords: [chord(0, minor), chord(5, dominant), chord(0, minor), chord(-2, major),
      chord(3, major), chord(5, dominant), chord(-2, major), chord(0, sus)],
    harmony: "pluck", lead: "mallet", groove: "hand",
    motifs: [[[0.25, 0, 0.34], [1, 2, 0.3], [1.75, 3, 0.3], [3, 2, 0.45]], [[0.75, 1, 0.35], [1.5, 4, 0.3], [2.5, 2, 0.4]]],
  },
  {
    file: "timberline", title: "Pines in the Rearview", bpm: 102, key: 52,
    chords: [chord(0, minor), chord(3, major), chord(5, sus), chord(-2, major),
      chord(-4, major), chord(5, minor), chord(3, major), chord(-5, dominant)],
    harmony: "pluck", lead: "felt", groove: "brush",
    motifs: [[[0.5, 1, 0.8], [1.75, 2, 0.52], [3.0, 4, 0.65]], [[1, 3, 0.7], [2.5, 2, 0.9]]],
  },
  {
    file: "main", title: "Clean Line", bpm: 118, key: 55,
    chords: [chord(0, major), chord(-3, minor), chord(-5, minor), chord(-5, dominant),
      chord(5, major), chord(4, minor), chord(2, minor), chord(-5, sus)],
    harmony: "keys", lead: "synth", groove: "pulse",
    motifs: [[[0.5, 1, 0.3], [1.25, 3, 0.42], [2.5, 4, 0.65]], [[0, 2, 0.45], [1.25, 1, 0.5], [2.75, 3, 0.6]]],
  },
  {
    file: "wildlands", title: "Dust over the Flats", bpm: 91, key: 50,
    chords: [chord(0, minor), chord(3, major), chord(-2, dominant), chord(0, minor),
      chord(5, minor), chord(-4, major), chord(-2, sus), chord(-5, dominant)],
    harmony: "strings", lead: "twang", groove: "brush",
    motifs: [[[0, 2, 0.8], [1.5, 1, 0.45], [2.75, 0, 0.6]], [[0.5, 1, 0.55], [2, 3, 0.65], [3.25, 2, 0.45]]],
  },
  {
    file: "gauntlet", title: "Thread the Needle", bpm: 124, key: 53,
    chords: [chord(0, minor), chord(3, minor), chord(-2, dominant), chord(0, minor),
      chord(5, minor), chord(-4, major), chord(-2, dominant), chord(-5, sus)],
    harmony: "keys", lead: "reed", groove: "break",
    motifs: [[[0.5, 0, 0.4], [1.25, 1, 0.28], [2.25, 3, 0.48]], [[0.25, 2, 0.35], [1, 3, 0.3], [2.75, 4, 0.6]]],
  },
  {
    file: "custom-track", title: "Road of Your Own", bpm: 100, key: 48,
    chords: [chord(0, major), chord(4, minor), chord(2, minor), chord(-5, dominant),
      chord(5, major), chord(-3, minor), chord(2, minor), chord(-5, sus)],
    harmony: "felt", lead: "keys", groove: "shuffle",
    motifs: [[[0.5, 2, 0.75], [2, 4, 0.85]], [[0, 3, 0.7], [1.5, 2, 0.4], [2.75, 1, 0.65]]],
  },
];

const grooves = {
  // Kick, snare or hand hit, hat, bass.
  float: [[0, 2.5], [2], [1.5, 3.5], [0, 2.5]],
  garage: [[0, 1.75, 2.5], [1, 3], [0.5, 1.5, 2.5, 3.62], [0, 0.75, 2, 2.75, 3.5]],
  tom: [[0, 2.25], [0.75, 2.75, 3.5], [1.5, 3.5], [0, 1.5, 2.5, 3.25]],
  pulse: [[0, 1, 2, 3], [1, 3], [0.5, 1.5, 2.5, 3.5], [0, 0.5, 1.5, 2, 2.5, 3.5]],
  hand: [[0, 2.5], [0.5, 1.75, 2.75, 3.5], [0.75, 1.5, 2.5, 3.25], [0, 1.5, 2.5]],
  shuffle: [[0, 2, 3.65], [1, 3], [0.66, 1.66, 2.66, 3.66], [0, 1.66, 2, 3.33]],
  brush: [[0, 2], [1, 3], [0.5, 1.5, 2.5, 3.5], [0, 2, 3.5]],
  break: [[0, 1.5, 2.75], [1, 3], [0.5, 1.75, 2.5, 3.5], [0, 0.75, 1.5, 2.75, 3.5]],
};

const instrument = {
  // [attack, release, partials]. Partials specify frequency ratio, level and decay.
  bass: [0.012, 0.12, [[1, 1, 1.15], [2, 0.32, 0.29], [3, 0.12, 0.16]]],
  keys: [0.009, 0.22, [[1, 0.8, 0.9], [2, 0.25, 0.8], [3, 0.24, 0.23], [5, 0.12, 0.07], [7.01, 0.08, 0.04]]],
  felt: [0.008, 0.25, [[1, 0.9, 1.3], [2.001, 0.31, 0.7], [3.005, 0.14, 0.31], [4.01, 0.11, 0.15]]],
  glass: [0.017, 0.36, [[1, 0.78, 1.3], [2.006, 0.27, 0.52], [3.014, 0.12, 0.24], [4.17, 0.16, 0.10]]],
  pad: [0.35, 0.62, [[1, 0.48, 8], [1.003, 0.39, 8], [2, 0.18, 6], [3.002, 0.08, 5]]],
  strings: [0.13, 0.38, [[1, 0.56, 8], [0.997, 0.35, 6], [2, 0.23, 5], [3, 0.15, 3], [4, 0.07, 2]]],
  pluck: [0.006, 0.15, [[1, 0.68, 0.58], [2, 0.30, 0.47], [3, 0.22, 0.21], [4, 0.19, 0.14], [6, 0.09, 0.08]]],
  twang: [0.006, 0.23, [[1, 0.66, 0.8], [2.002, 0.32, 0.44], [3, 0.28, 0.22], [4, 0.21, 0.13], [5, 0.16, 0.09]]],
  mallet: [0.009, 0.18, [[1, 0.96, 0.42], [2.75, 0.16, 0.13], [4.03, 0.16, 0.08], [6.2, 0.08, 0.04]]],
  synth: [0.036, 0.22, [[1, 0.59, 2], [1.005, 0.29, 2], [2, 0.19, 1.2], [3, 0.28, 0.7], [5, 0.08, 0.35]]],
  reed: [0.033, 0.19, [[1, 0.72, 1.5], [2, 0.10, 0.65], [3, 0.24, 0.7], [5.002, 0.10, 0.28]]],
};

function render(score, seed) {
  const beat = 60 / score.bpm;
  const bars = 16;
  const length = Math.round(bars * 4 * beat * rate);
  const left = new Float32Array(length);
  const right = new Float32Array(length);
  const [kicks, snares, hats, bassline] = grooves[score.groove];
  const soft = score.groove === "float";
  const hand = score.groove === "hand" || score.groove === "tom";
  const sustained = score.harmony === "pad" || score.harmony === "strings";
  let randomState = seed;

  function noise() {
    randomState = (Math.imul(randomState, 1664525) + 1013904223) >>> 0;
    return randomState / 2147483648 - 1;
  }

  function mix(at, sample, pan, gain, send) {
    const frame = at % length;
    left[frame] += sample * gain * (1 - pan);
    right[frame] += sample * gain * (1 + pan);
    if (send > 0) {
      const echo = (at + Math.round(beat * 0.75 * rate)) % length;
      const tail = (at + Math.round(beat * 1.5 * rate)) % length;
      left[echo] += sample * gain * send * (0.74 + pan);
      right[echo] += sample * gain * send * (0.74 - pan);
      left[tail] += sample * gain * send * 0.25;
      right[tail] += sample * gain * send * 0.34;
    }
  }

  function note(kind, midi, time, duration, gain, pan, send = 0) {
    const [attack, release, partials] = instrument[kind];
    const frequency = 440 * 2 ** ((midi - 69) / 12);
    const start = Math.round(time * beat * rate);
    const hold = duration * beat;
    const frames = Math.ceil((hold + release) * rate);
    const phases = partials.map(() => noise() * 0.22);
    for (let i = 0; i < frames; i++) {
      const t = i / rate;
      const a = Math.min(t / attack, 1);
      const r = Math.min((hold + release - t) / release, 1);
      const phase = tau * frequency * t;
      let value = 0;
      for (let part = 0; part < partials.length; part++) {
        const [ratio, level, decay] = partials[part];
        value += Math.sin(phase * ratio + phases[part]) * level * Math.exp(-t / decay);
      }
      mix(start + i, value * a * r * r, pan, gain, send);
    }
  }

  function drum(kind, time, gain, pan) {
    const start = Math.round(time * beat * rate);
    const duration = kind === "kick" || kind === "hand" ? 0.27 : 0.14;
    const frames = Math.round(duration * rate);
    let slow = 0;
    let fast = 0;
    for (let i = 0; i < frames; i++) {
      const t = i / rate;
      const white = noise();
      slow += (white - slow) * 0.11;
      fast += (white - fast) * 0.42;
      const band = fast - slow;
      let value;
      if (kind === "kick") {
        const phase = tau * (49 * t + 2 * (1 - Math.exp(-t * 33)));
        value = Math.sin(phase) * Math.exp(-t * 18) + band * 0.10 * Math.exp(-t * 92);
      } else if (kind === "hand") {
        const pitch = score.groove === "tom" ? 98 : 168;
        value = (Math.sin(tau * pitch * t) + 0.32 * Math.sin(tau * pitch * 1.48 * t)) * Math.exp(-t * 28)
          + band * 0.45 * Math.exp(-t * 44);
      } else if (kind === "snare") {
        value = band * 1.8 * Math.exp(-t * 32) + Math.sin(tau * 176 * t) * 0.23 * Math.exp(-t * 48);
      } else {
        value = (white - fast) * Math.exp(-t * 48) + band * 0.31 * Math.exp(-t * 34);
      }
      const envelope = Math.min(t / 0.003, 1) * Math.min((duration - t) / 0.035, 1);
      mix(start + i, value * envelope, pan, gain, kind === "kick" ? 0 : 0.05);
    }
  }

  for (let bar = 0; bar < bars; bar++) {
    const start = bar * 4;
    const [offset, tones] = score.chords[bar % score.chords.length];
    const root = score.key + offset;
    const breakdown = bar === 8 || bar === 9;
    const arrangementGain = breakdown ? 0.75 : 1;

    for (const time of kicks) {
      if (!breakdown || time === 0) {
        drum("kick", start + time, soft ? 0.13 : 0.20, 0);
      }
    }
    for (const time of snares) {
      drum(hand ? "hand" : "snare", start + time, (soft ? 0.05 : 0.10) * arrangementGain, time < 2 ? -0.16 : 0.13);
    }
    for (const time of hats) {
      drum("hat", start + time, (0.034 + 0.012 * noise()) * arrangementGain, 0.30);
    }
    for (let step = 0; step < bassline.length; step++) {
      const time = bassline[step];
      const duration = Math.min((bassline[step + 1] ?? 4) - time - 0.09, soft ? 1.65 : 0.65);
      const pitch = root - 12 + (step > 0 && step === bassline.length - 1 && bar % 2 ? 7 : 0);
      note("bass", pitch, start + time, duration, soft ? 0.095 : 0.13, 0);
    }

    if (sustained) {
      for (let voice = 0; voice < 4; voice++) {
        note(score.harmony, root + tones[voice], start, 3.85, 0.033, (voice - 1.5) * 0.27, 0.12);
      }
      if (bar % 4 === 2) {
        note("glass", root + tones[4] + 12, start + 1.5, 1.0, 0.036, 0.39, 0.23);
      }
    } else if (score.harmony === "pluck" || score.harmony === "felt") {
      const arpeggio = [0, 2, 1, 3, 2, 4, 1];
      for (let step = 0; step < arpeggio.length; step++) {
        const time = step * 0.5 + (step % 2) * 0.035;
        note(score.harmony, root + tones[arpeggio[step]], start + time, 0.71, 0.068 * arrangementGain, step % 2 ? -0.28 : 0.24, 0.13);
      }
    } else {
      const stabs = score.groove === "garage" ? [0.5, 1.5, 2.75] : [0, 1.75, 3.25];
      for (const time of stabs) {
        for (let voice = 1; voice <= 4; voice++) {
          note(score.harmony, root + tones[voice], start + time + voice * 0.012, 0.55,
            0.039 * arrangementGain, (voice - 2.5) * 0.32, 0.13);
        }
      }
    }

    // Leave space around the hook, with a softer answer in the second half.
    if (bar % 4 !== 3) {
      for (const [time, tone, duration] of score.motifs[bar % 2]) {
        const pitch = root + 12 + (tones[tone] ?? 12);
        const variation = bar >= 8 && bar % 4 === 2 ? -12 : 0;
        note(score.lead, pitch + variation, start + time, duration, 0.093 * arrangementGain, 0.12, 0.18);
      }
    }
  }

  const pcm = Buffer.alloc(length * 4);
  let energy = 0;
  let peak = 0;
  for (let i = 0; i < length; i++) {
    energy += left[i] ** 2 + right[i] ** 2;
    peak = Math.max(peak, Math.abs(left[i]), Math.abs(right[i]));
  }
  const rms = Math.sqrt(energy / (length * 2));
  const gain = Math.min(0.087 / rms, 0.84 / peak);
  for (let i = 0; i < length; i++) {
    pcm.writeInt16LE(Math.round(left[i] * gain * 32767), i * 4);
    pcm.writeInt16LE(Math.round(right[i] * gain * 32767), i * 4 + 2);
  }
  return pcm;
}

for (const [index, score] of scores.entries()) {
  const pcm = render(score, 41751 + index * 119);
  const filename = fileURLToPath(new URL(score.file + ".ogg", output));
  const result = spawnSync(ffmpeg, [
    "-hide_banner", "-loglevel", "error", "-y",
    "-f", "s16le", "-ar", String(rate), "-ac", "2", "-i", "pipe:0",
    "-c:a", "libvorbis", "-q:a", "4", "-metadata", "title=" + score.title, filename,
  ], { input: pcm, stdio: ["pipe", "inherit", "inherit"] });
  if (result.error || result.status !== 0) {
    throw result.error ?? new Error("Could not encode " + score.title);
  }
  console.log(`${score.title} (${score.file}, ${(pcm.length / (rate * 4)).toFixed(1)} s)`);
}

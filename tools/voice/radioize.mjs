// The radio treatment lines.mjs gives a take, for a take recorded clean (line.mjs, or picked from
// auditions): trimmed, through vox() at the same wear / hiss and the seed lines.mjs would use for
// that line id, levelled the same. So a clean pick heard over the radio sits with the rest.
//   node tools/voice/radioize.mjs <clean.wav> <out.wav> <line id> [--wear 0.7]
// e.g. the Soldier-class bite scream (Tsukikage's scream_3 audition):
//   node tools/voice/radioize.mjs audio/radio/seat/soldier_in_02_bite.wav audio/radio/soldier_in_02_bite.wav soldier_in_02_bite

import { readFileSync, writeFileSync } from 'node:fs';
import { normalise, readWav, trim, vox, writeWav } from '../gpt-room/audiofx.mjs';

const argv = process.argv.slice(2);
const wi = argv.indexOf('--wear');
const WEAR = wi >= 0 ? Number(argv.splice(wi, 2)[1]) : 0.7;
const [inp, out, id] = argv;
if (!inp || !out || !id) throw new Error('usage: radioize.mjs <clean.wav> <out.wav> <line id> [--wear 0.7]');
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;  // (lines.mjs's)
const dry = trim(readWav(readFileSync(inp)));
const wet = normalise(vox(dry, { wear: WEAR, hiss: 0.6, seed: seedOf(id) }), 0.95);
writeFileSync(out, writeWav(wet));
console.log(`wrote ${out} (${(wet.length / 24000).toFixed(2)} s, from ${(dry.length / 24000).toFixed(2)} s clean)`);

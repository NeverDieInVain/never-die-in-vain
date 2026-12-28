// Gemini listening QC for a briefing: the old per-line set vs one-take split sets, each rendered as
// the full briefing (steps in order, 0.8 s apart, as the projector plays them). The versions go in
// one message under shuffled letters, judged with a fresh context (only this message: room CONFIG
// maxMessages 1), posted as Claude in the gpt-room "sound" room.
//   node tools/voice/onetake_qc.mjs <mission | name=id,...> <label>=<full.wav> ... [--room sound] [--seed N]
//        [--watch "terms to check"] [--what "what the recording is"]
// (--watch primes Gemini: it then tends to 'hear' that error everywhere; check a suspect word blind.)
// Prints Gemini's reply and the letter -> label key.

import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';
import { resolveSet } from './onetake_set.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv.splice(i, 2)[1] : d;
};
const ROOM = opt('--room', 'sound');
let seed = Number(opt('--seed', 7));
const WATCH = opt('--watch', '');
const WHAT = opt('--what', 'the same mission briefing');
const [spec, ...pairs] = argv;
const set = resolveSet(spec);
const missionId = set.name;
const steps = set.lines;
const brief = JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8'));
const radio = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
const who = steps[0].speaker ? radio.speakers[steps[0].speaker] : brief.speaker;
const versions = pairs.map((p) => ({ label: p.split('=')[0], file: p.slice(p.indexOf('=') + 1) }));
for (let i = versions.length - 1; i > 0; i--) {
  seed = (seed * 1103515245 + 12345) >>> 0;
  const j = seed % (i + 1);
  [versions[i], versions[j]] = [versions[j], versions[i]];
}
const tmp = path.join(os.tmpdir(), 'onetake_qc');
mkdirSync(tmp, { recursive: true });
const files = versions.map((v, k) => {
  const letter = String.fromCharCode(65 + k);
  const mp3 = path.join(tmp, `${missionId}_${letter}.mp3`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', v.file, '-ac', '1', '-b:a', '96k', mp3]);
  v.letter = letter;
  return mp3;
});
const script = steps.map((l, k) => `${k + 1}. ${l.ja}  (${l.en}) [${l.tags ?? ''}]`).join('\n');
const prompt = `Voice QC, fresh listen please. ${versions.length} attached recordings (${versions.map((v) => v.letter).join(', ')}, in that order) are ${versions.length} versions of ${WHAT} in a Japanese war game, spoken in a small briefing room by ${who.name}: ${who.about} Each recording plays the ${steps.length} steps in order with about 0.8 s of silence between steps. The script (the step's direction tags in brackets):\n${script}\n\n` +
  'For EACH version give:\n' +
  '1. CONSISTENCY 1-10: does every step sound like the same person in one continuous session (same timbre, pitch, mood, pace, mic distance)? Name any step that sounds like a different person, register or session.\n' +
  '2. PRONUNCIATION: any wrong, missing or extra word, or mispronounced name/term (list step number and what you heard).' + (WATCH ? ' Watch: ' + WATCH : '') + '\n' +
  '3. CUTS: any step whose first or last sound is clipped or chopped, or a step that ends abruptly mid-breath (step number, start or end).\n' +
  '4. PERFORMANCE 1-10: natural, in character, suits each step\'s direction.\n' +
  'Then rank the versions best to worst for shipping, one line: "RANK: X > Y > ...".';
CONFIG.maxMessages = 1;
CONFIG.maxAudio = versions.length;
post(ROOM, 'claude', prompt, { attachments: files });
const replies = await ask(ROOM, 'gemini');
for (const m of replies) console.log(m.text);
console.log('\nKEY: ' + versions.map((v) => `${v.letter}=${v.label}`).join(' '));

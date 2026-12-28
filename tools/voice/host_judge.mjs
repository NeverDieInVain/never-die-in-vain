// 2026-11-07 radio host audition QC: Gemini listens to ONE take per message (a fresh context each, the gpt-room
// "sound" room, as tools/trailer/scream_judge.mjs). Its scores run generous, so the pick also uses STT and loudness.
//   node tools/voice/host_judge.mjs <dir> [take.wav ...]      (no takes: every .wav in <dir>)
// Prints "N/10  sultry S  silk K  wit W  noises?  <take>  why" per take, and writes <dir>/judge.json.
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';

const argv = process.argv.slice(2);
const HONEY = argv.includes('--honey');  // the Developer's second round: less vocal fry, a sexier smooth honey radio voice
const [dir, ...only] = argv.filter((a) => a !== '--honey');
const takes = (only.length ? only : readdirSync(dir).filter((f) => f.endsWith('.wav'))).map((f) => path.basename(f));
const store = path.join(dir, HONEY ? 'judge_honey.json' : 'judge.json');
const done = existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};
const PROMPT = 'Voice casting, a fresh listen please: ONE attached clip. An overnight host on an international English-language ' +
  'radio show in a grim war game, 1998. She must be sultry and silky smooth: a low, close-to-the-mic voice, unhurried, bone-dry, ' +
  'amused and unshockable, the kind of voice that keeps lonely people awake. A 10 is a real late-night radio legend. Anything ' +
  'perky, announcer-like, audiobook-narrator, meditation/ASMR, breathy porn parody, cartoon vamp, flat, or robotic scores 3 or less. ' +
  'Be brutal: most takes should score 5 or less.\n\nReply with exactly these lines first:\nSCORE: N/10\nSULTRY: N/10\nSILK: N/10 ' +
  '(smoothness, texture)\nWIT: N/10 (dry timing, sounds like she means it)\nNOISES: any yawn, sigh, laugh, stray noise, glitch or mispronounced word? ' +
  'none, or name it with its time\nthen one short line why.';
const PROMPT_HONEY = 'Voice casting, a fresh listen please: ONE attached clip. An overnight host on an international English-language ' +
  'radio show. The brief: the classic smooth honey radio voice, warm, full and rich with a sustained tone through the ends of her ' +
  'sentences, sexy and relaxed, close to the mic. Vocal fry (creak, gravel, a rattle at the ends of phrases) is the main fault. ' +
  'Breathy, whispery, ASMR, perky, audiobook-narrator or cartoon-vamp also fail. Be brutal: most takes should score 5 or less.\n\n' +
  'Reply with exactly these lines first:\nSCORE: N/10\nSMOOTH: N/10 (10 = no vocal fry at all, 1 = creaks constantly)\nHONEY: N/10 ' +
  '(warm, full, rich tone)\nSEXY: N/10 (allure, without parody)\nNOISES: any yawn, sigh, laugh, stray noise, glitch or mispronounced word ' +
  '("Kobe" must be KO-bay)? none, or name it with its time\nthen one short line why.';
const LABELS = HONEY ? ['SMOOTH', 'HONEY', 'SEXY'] : ['SULTRY', 'SILK', 'WIT'];
for (const t of takes) {
  if (done[t]) continue;
  const mp3 = path.join(os.tmpdir(), `host_${t.replace(/\.wav$/, '')}.mp3`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', path.join(dir, t), '-ac', '1', '-b:a', '160k', mp3]);
  let reply = '';
  for (let tries = 0; tries < 3 && !/SCORE/i.test(reply); tries++) {
    try {
      CONFIG.maxMessages = 1;
      CONFIG.maxAudio = 1;
      post('sound', 'claude', HONEY ? PROMPT_HONEY : PROMPT, { attachments: [mp3] });
      reply = (await ask('sound', 'gemini')).map((m) => m.text).join('\n');
    } catch (e) {
      reply = `(error ${e.message})`;
    }
  }
  const num = (k) => Number((reply.match(new RegExp(`${k}\\W*(\\d+(?:\\.\\d+)?)\\s*/\\s*10`, 'i')) ?? [])[1] ?? NaN);
  const noises = (reply.match(/NOISES\W*(.*)/i) ?? [])[1] ?? '?';
  const why = reply.split('\n').filter((x) => x.trim() && !/^\W*(SCORE|SULTRY|SILK|WIT|SMOOTH|HONEY|SEXY|NOISES)/i.test(x.trim()))[0] ?? '';
  const d = { score: num('SCORE'), noises: noises.trim().slice(0, 120), why: why.trim().slice(0, 220) };
  for (const l of LABELS) d[l.toLowerCase()] = num(l);
  done[t] = d;
  writeFileSync(store, JSON.stringify(done, null, 1));
  console.log(`${String(d.score).padStart(4)}/10  ${LABELS.map((l) => `${l.toLowerCase()} ${d[l.toLowerCase()]}`).join('  ')}  ${t}  [${d.noises}]  ${d.why}`);
}

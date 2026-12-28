// Gemini listens to voice takes, one clip per message (a fresh context each, the gpt-room "sound" room), and
// scores the acting: a dramatic radio line must sound like a real person in that moment, and any yawn, sigh,
// laugh or stray noise is named and fails (the Developer 2026-11-05: "a literal yawn in one of the takes";
// docs: memory voice-qc-before-showing). It's told the line each take should say (pool lines: data/pilot_pool.json).
//   node tools/voice/take_judge.mjs <store.json> <take.wav> [...]
// A pool cache take (sound-inbox/pilotgen/<voice>/line_<id>.wav) is keyed "<voice>:<file>" and judged against
// pool line <id>; any other take by its file name, with no line text. Already-judged takes are skipped (delete
// the key from the store to judge again). Prints "N/10 en E conv C  <take>  [noises]  why" per take.
// The room's OpenRouter key: after the Developer updates it in the registry, run with `env -u OPENROUTER_API_KEY`
// (room.mjs reads the process env before the registry).
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const [store, ...files] = process.argv.slice(2);
const LINES = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8')).lines;
const done = existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};

function promptFor(f) {
  const id = /pilotgen/.test(f) ? path.basename(f).replace(/^line_/, '').replace(/\.wav$/, '') : '';
  const l = LINES[id];
  const line = l ? `The line is ${JSON.stringify(l.ja)} ("${l.en}"), delivery: ${l.tags}. ` : '';
  return 'Voice casting, a fresh listen please: ONE attached clip, a young soldier-pilot on the radio in a grim anime mecha war ' +
    '(alien monsters overrunning Japan, 1998). ' + line +
    'Combat is high stress: the take must sound like a real person in that moment, committed the whole way (no polite or spoken setup ' +
    'before a scream). Anything flat, sleepy, whiny, hammy, cartoonish, comic, sing-song or melodramatic scores 3 or less; ANY yawn, ' +
    'sigh, bored sound, laugh (unless the line asks for one), or stray non-word noise scores 1 and must be named; a glitch, robotic ' +
    'artefact, wrong or garbled Japanese scores 1. Be brutal: most takes should score 6 or less.\n\n' +
    'Reply with exactly these lines first:\nSCORE: N/10\nENERGY: N/10\nCONVICTION: N/10\n' +
    'NOISES: any yawn / sigh / laugh / stray noise? none, or say what and where\nWORDS: the line as written? yes/no (what you hear)\n' +
    'then one short line why.';
}

for (const f of files) {
  const t = /pilotgen/.test(f) ? `${path.basename(path.dirname(f))}:${path.basename(f)}` : path.basename(f);
  if (done[t]) continue;
  const mp3 = path.join(os.tmpdir(), `take_judge_${t.replace(/\.wav$/, '').replace(/[:/\\]/g, '_')}.mp3`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', f, '-ac', '1', '-b:a', '128k', mp3]);
  let reply = '';
  for (let k = 0; k < 3 && !/SCORE/i.test(reply); k++) {
    try {
      CONFIG.maxMessages = 1;
      CONFIG.maxAudio = 1;
      post('sound', 'claude', promptFor(f), { attachments: [mp3] });
      reply = (await ask('sound', 'gemini')).map((m) => m.text).join('\n');
    } catch (e) {
      reply = `(error ${e.message})`;
    }
  }
  const plain = reply.replace(/[*_#`]/g, '');
  const num = (k) => Number((plain.match(new RegExp(`${k}\\W*(\\d+(?:\\.\\d+)?)`, 'i')) ?? [])[1] ?? NaN);
  const field = (k) => ((plain.match(new RegExp(`${k}\\W*([^\\n]*)`, 'i')) ?? [])[1] ?? '').trim();
  const why = plain.split('\n').filter((x) => x.trim() && !/^\s*(SCORE|ENERGY|CONVICTION|NOISES|WORDS)/i.test(x))[0] ?? '';
  done[t] = { score: num('SCORE'), energy: num('ENERGY'), conv: num('CONVICTION'), noises: field('NOISES'), words: field('WORDS'), why: why.trim().slice(0, 200) };
  writeFileSync(store, JSON.stringify(done, null, 1));
  const d = done[t];
  console.log(`${String(d.score).padStart(4)}/10 en ${d.energy} conv ${d.conv}  ${t}  [${d.noises}] [${d.words}]  ${d.why}`);
}

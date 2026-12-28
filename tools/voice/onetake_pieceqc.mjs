// Per-piece listening QC of a split one-take session (tools/voice/onetake_split.py): the pieces go to
// Gemini in contact sheets (clipsheet.mjs: a soft beep between clips), a fresh context per sheet (room
// "sound", CONFIG.maxMessages 1), PASS / REJECT per piece for the exact words, pronunciation and clean
// starts/ends, plus whether the sheet sounds like one session. For modular lines (Kuze's sortie
// pieces) that are recombined in any order, so each piece has to stand alone.
//   node tools/voice/onetake_pieceqc.mjs <sound-inbox/onetake/<set>/takeN> [--per 6] [--only id,id]
// Prints one verdict line per piece and "REJECT id,id" at the end.

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv.splice(i, 2)[1] : d;
};
const PER = Number(opt('--per', 6));
const ONLY = opt('--only', '');
const base = argv[0];
const meta = JSON.parse(readFileSync(`${base}.json`, 'utf8'));
const lines = Object.fromEntries(JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8')).lines.map((l) => [l.id, l]));
const radio = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
let isRadio = false;
for (const f of ['radio_lines_landing.json', 'radio_lines_seawall.json', 'radio_lines_armynet.json']) {
  try {  // (radio barks read as a one-take session: speaker, tags, ja / en)
    for (const [k, v] of Object.entries(JSON.parse(readFileSync(path.join(ROOT, 'data', f), 'utf8')).lines)) if (!lines[k]) (lines[k] = { id: k, ...v }), (isRadio = true);
  } catch (e) {
    // (not there)
  }
}
let ids = meta.spans.map((s) => s.id).filter((id) => !id.startsWith('_'));
if (ONLY) ids = ids.filter((id) => ONLY.split(',').includes(id));
const sp = process.env.SPEAKER ?? lines[ids[0]].speaker;  // (SPEAKER=<id>: as onetake.mjs)
const who = sp ? radio.speakers[sp] : JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8')).speaker;
const rejects = [];
for (let i = 0; i < ids.length; i += PER) {
  const batch = ids.slice(i, i + PER);
  const sheet = path.join(os.tmpdir(), `pieceqc_${path.basename(path.dirname(base))}_${i / PER}.wav`);
  execFileSync('node', [path.join(ROOT, 'tools/voice/clipsheet.mjs'), sheet, ...batch.map((id) => `${base}_split/${id}.wav`)], { stdio: 'ignore' });
  const mp3 = sheet.replace(/\.wav$/, '.mp3');
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', sheet, '-ac', '1', '-b:a', '96k', mp3]);
  const list = batch.map((id, k) => `${k + 1}. ${lines[id].ja}  (${lines[id].en}) ${lines[id].tags ?? ''}`).join('\n');
  const prompt = `Voice QC, fresh listen please. The attached sheet has ${batch.length} clips (a soft beep between them): ${isRadio ? 'radio calls' : 'briefing lines'} of a Japanese war game, spoken ${isRadio ? 'over a combat radio, in the heat of battle,' : 'in a briefing room'} by ${who.name}: ${who.about}\nThe clips should say exactly:\n${list}\n\n` +
    'For EACH clip one line starting with its number: "N: PASS" or "N: REJECT", then a few words why. REJECT a wrong, missing or extra word, a mispronounced word, a first or last sound that is clipped or chopped, a glitch, or a delivery that does not suit the line. ' +
    'Then one line "SESSION: X/10": do all clips sound like the same speaker in one recording session (same timbre, pitch, mood, mic)? Name any clip that does not.';
  CONFIG.maxMessages = 1;
  CONFIG.maxAudio = 1;
  post('sound', 'claude', prompt, { attachments: [mp3] });
  const reply = (await ask('sound', 'gemini')).map((m) => m.text).join('\n');
  batch.forEach((id, k) => {
    const m = reply.match(new RegExp(`(?:^|\\n)\\W*${k + 1}\\W*[:.)-]\\W*(PASS|REJECT)([^\\n]*)`, 'i'));
    const v = m ? m[1].toUpperCase() : 'UNREAD';
    console.log(`${v.padEnd(6)} ${id}${m ? '  ' + m[2].trim().slice(0, 140) : ''}`);
    if (v !== 'PASS') rejects.push(id);
  });
  console.log(`  ${(reply.match(/SESSION[^\n]*/i) ?? ['SESSION: ?'])[0].slice(0, 200)}`);
}
console.log(`REJECT ${rejects.length ? rejects.join(',') : '-'}`);

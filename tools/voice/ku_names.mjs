// Kurenai's own name clips: every callsign in the pool (data/pilot_pool.json "callsigns"), once each, as she says it
// ("ドージ。"), clean (no radio), on her own voice sheet (KU: eleven_v4, her settings). ONE set for every use: the
// newcomer welcome now, and the radio later (bank these same takes with the radio chain; never record them again for
// another use, the Developer 2026-12-01: "dont record them AGAIN just for the mission briefing"). No rank variants. Raw takes to sound-inbox/ku_names/<key>.wav + suite.json (id -> {text}) for tools/voice/suite_stt.mjs;
// tools/voice/ku_names_pack.py levels them to her briefing and writes audio/briefing/names/<key>.ogg.
//   node tools/voice/ku_names.mjs [--conc 6] [--force] [--only key,key] [--salt S]
// <key> = <callsign, lower case, non-alphanumerics as _> (PilotGen.name_clip builds the same).
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pcm16ToFloat, trim, writeWav } from '../gpt-room/audiofx.mjs';
import { sheet, voiceSettings } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => { const i = argv.indexOf(f); if (i < 0) return d; const v = argv[i + 1]; argv.splice(i, 2); return v; };
const CONC = Number(opt('--conc', 6));
const ONLY = opt('--only', '');
const SALT = String(opt('--salt', ''));
const FORCE = argv.includes('--force');
const OUT = path.join(ROOT, 'sound-inbox/ku_names');
mkdirSync(OUT, { recursive: true });
let key = process.env.ELEVENLABS_API_KEY;
if (!key) key = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];

export const nameKey = (cs) => String(cs).toLowerCase().replace(/[^a-z0-9]+/g, '_');

const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const voice = sheet('KU')?.voice;
const settings = { ...voiceSettings('KU', 'calm'), stability: 0.5 };
let jobs = [];
for (const c of P.callsigns) jobs.push({ k: nameKey(c.en), text: `[calm] ${c.ja}。`, ja: c.ja });
if (ONLY) jobs = jobs.filter((j) => ONLY.split(',').includes(j.k));
const store = path.join(OUT, 'suite.json');
const meta = existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};
const todo = jobs.filter((j) => FORCE || ONLY || !existsSync(path.join(OUT, `${j.k}.wav`)));
console.log(`${jobs.length} names, ${todo.length} to record, voice ${voice}`);
let next = 0;
let n = 0;
await Promise.all(Array.from({ length: CONC }, async () => {
  while (next < todo.length) {
    const j = todo[next++];
    const body = { text: j.text, model_id: 'eleven_v4', voice_settings: settings };
    if (SALT) body.seed = [...(j.k + SALT)].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;
    for (let attempt = 0; attempt < 8; attempt++) {
      const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice}?output_format=pcm_24000`, {
        method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      }).catch((e) => ({ ok: false, status: 0, text: async () => String(e) }));
      if (res.ok) {
        const x = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
        writeFileSync(path.join(OUT, `${j.k}.wav`), writeWav(x, 24000));
        meta[j.k] = { text: j.ja, secs: +(x.length / 24000).toFixed(2) };
        if (++n % 50 === 0) { writeFileSync(store, JSON.stringify(meta, null, 1)); console.log(`  ${n}/${todo.length}`); }
        break;
      }
      const why = `${res.status} ${(await res.text()).slice(0, 160)}`;
      if (attempt === 7 || (res.status && res.status < 500 && res.status !== 429)) { console.log(`ERR ${j.k}: ${why}`); break; }
      await new Promise((r) => setTimeout(r, 1500 * (attempt + 1)));
    }
  }
}));
writeFileSync(store, JSON.stringify(meta, null, 1));
console.log(`done: ${n} recorded`);

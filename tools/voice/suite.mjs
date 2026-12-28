// A voice's FULL generated-pilot suite on eleven_v4, the docs/VOICE_PROMPTING.md way (the Developer 2026-11-19:
// "record kaori's full suite of lines"): every pool line (data/pilot_pool.json) for that gender, the line's real
// Japanese as written (not the old kana "say"), ONE voice-only tag picked from its old tag stack, stability 0.5.
// A review set (one wav per line id): nothing here goes into the game's banks.
//   node tools/voice/suite.mjs <voice_id> <out_dir> <female|male> [--conc 4] [--salt S] [--only id,id]
// Skips lines already recorded in out_dir (--salt: a fresh take of --only lines). Writes out_dir/suite.json
// (id -> {text, tag, secs}).
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pcm16ToFloat, trim, writeWav } from '../gpt-room/audiofx.mjs';
import { LOUD_CATS, v4Ja, v4Tag } from './v4_text.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => { const i = argv.indexOf(f); if (i < 0) return d; const v = argv[i + 1]; argv.splice(i, 2); return v; };
const CONC = Number(opt('--conc', 4));
const SALT = String(opt('--salt', ''));
const ONLY = opt('--only', '');
const [voiceId, out, gender] = argv;
mkdirSync(out, { recursive: true });
let key = process.env.ELEVENLABS_API_KEY;
if (!key) key = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];

// The one tag and the Japanese: tools/voice/v4_text.mjs (restraint: LOUD only for the LOUD_CATS).

const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
let ids = Object.keys(P.lines).filter((k) => P.lines[k]?.ja && [undefined, gender].includes(P.lines[k].gender));
if (ONLY) ids = ONLY.split(',');
const store = path.join(out, 'suite.json');
const meta = existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};
const todo = ids.filter((k) => ONLY || !existsSync(path.join(out, `${k}.wav`)));
console.log(`${ids.length} lines, ${todo.length} to record`);

let next = 0;
let n = 0;
await Promise.all(Array.from({ length: CONC }, async () => {
  while (next < todo.length) {
    const id = todo[next++];
    const l = P.lines[id];
    const loud = l.v4_loud ?? LOUD_CATS.has(id.replace(/\.[^.]*$/, ''));  // (v4_loud: a line's own say, e.g. a DESCEND alt)
    const ja = v4Ja(l.v4_say ?? l.ja, loud);  // (v4_say: a calmer / corrected reading for v4)
    const tag = l.v4_tag ?? v4Tag(l.tags, loud);  // (v4_tag: a hand-picked tag, e.g. sd.c [sad])
    const text = tag ? `${tag} ${ja}` : ja;
    const body = { text, model_id: 'eleven_v4', voice_settings: { stability: 0.5, similarity_boost: 0.75 } };
    if (SALT) body.seed = [...(id + SALT)].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;
    for (let attempt = 0; attempt < 8; attempt++) {
      const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId}?output_format=pcm_24000`, {
        method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      }).catch((e) => ({ ok: false, status: 0, text: async () => String(e) }));
      if (res.ok) {
        const x = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
        writeFileSync(path.join(out, `${id}.wav`), writeWav(x));
        meta[id] = { text, tag, en: l.en, secs: +(x.length / 24000).toFixed(2) };
        if (++n % 25 === 0) { writeFileSync(store, JSON.stringify(meta, null, 1)); console.log(`  ${n}/${todo.length}`); }
        break;
      }
      const why = `${res.status} ${(await res.text()).slice(0, 160)}`;
      if (attempt === 7 || (res.status && res.status < 500 && res.status !== 429)) { console.log(`ERR ${id}: ${why}`); break; }
      await new Promise((r) => setTimeout(r, 3000 * (attempt + 1)));
    }
  }
}));
writeFileSync(store, JSON.stringify(meta, null, 1));
console.log(`done: ${n} recorded`);

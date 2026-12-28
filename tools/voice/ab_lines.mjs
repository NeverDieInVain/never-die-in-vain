// Before / after: radio_lines.json lines (any speaker) re-recorded the docs/VOICE_PROMPTING.md way (eleven_v4, the
// real Japanese, ONE tag picked like suite.mjs, stability 0.5, wordless scream segments dropped), next to the
// game's current take. (The Developer 2026-11-19: "give me a before and after of HERO, for a suite of 5 lines".)
//   node tools/voice/ab_lines.mjs <voice_id> <out_dir> <voice suffix e.g. hero> <line_id> [<line_id>...]
// -> out_dir/<id>_after.wav, <id>_before.wav (copied from audio/radio/<id>_<suffix>.wav), ab.json
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pcm16ToFloat, trim, writeWav } from '../gpt-room/audiofx.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const [voiceId, out, suffix, ...ids] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
let key = process.env.ELEVENLABS_API_KEY;
if (!key) key = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];
const L = {};
for (const f of readdirSync(path.join(ROOT, 'data')).filter((f) => /^radio_lines.*\.json$/.test(f))) Object.assign(L, JSON.parse(readFileSync(path.join(ROOT, 'data', f), 'utf8')).lines ?? {});
const PICK = [
  [/screaming at the top|blood-curdling|screaming in (agony|anguish)|shrieking|screaming/, '[screaming]'],
  [/yelling/, '[yelling]'], [/shouting|roaring/, '[shouting]'],
  [/terrified|hysterical/, '[terrified]'], [/panicked|frantic/, '[panicked]'],
  [/furious|enraged|vicious|fierce|aggressive/, '[furious]'], [/angry|exasperated/, '[angry]'],
  [/desperate|pleading|strained|pained/, '[desperate]'], [/sobbing|crying|devastated|anguished|voice breaking|voice cracking/, '[crying]'],
  [/whisper/, '[whispering]'], [/exhausted|tired/, '[exhausted]'], [/nervous|uneasy|scared|shaky/, '[nervous]'],
  [/relieved/, '[relieved]'], [/wry|sarcastic|joking|teasing|smirking/, '[wry]'], [/grim|cold|flat/, '[grim]'],
  [/quiet|soft|gentle|calm/, '[calm]'], [/tense|focused|determined|firm/, '[tense]'],
];
const tagOf = (t) => { t = String(t ?? '').toLowerCase(); for (const [re, tag] of PICK) if (re.test(t)) return tag; return ''; };
const meta = {};
for (const id of ids) {
  const l = L[id];
  // the words only: no scream-only segment (docs/VOICE_PROMPTING.md rule 9), a single ！
  const ja = String(l.ja).split(/(?<=[、。！？…—])/).filter((g) => !/^[うぎきひいわあぁぃやゃごぼがッっー〜~—…！]+$/.test(g) || [...g.replace(/[—…！]/g, '')].length < 3).join('').replace(/！！+/g, '！').replace(/[—…]+$/, '！');
  const tag = tagOf(l.tags);
  const text = tag ? `${tag} ${ja}` : ja;
  const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId}?output_format=pcm_24000`, {
    method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ text, model_id: 'eleven_v4', voice_settings: { stability: 0.5, similarity_boost: 0.75 } }),
  });
  if (!res.ok) { console.log(`ERR ${id} ${res.status} ${(await res.text()).slice(0, 150)}`); continue; }
  writeFileSync(path.join(out, `${id}_after.wav`), writeWav(trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())))));
  const before = path.join(ROOT, 'audio/radio', `${id}_${suffix}.wav`);
  if (existsSync(before)) copyFileSync(before, path.join(out, `${id}_before.wav`));
  meta[id] = { before_tags: l.tags, before_ja: l.ja, after: text, en: l.en };
  console.log(`${id}: ${l.tags} ${l.ja}  ->  ${text}`);
}
writeFileSync(path.join(out, 'ab.json'), JSON.stringify(meta, null, 1));

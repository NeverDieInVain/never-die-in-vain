// Parallel fresh-context Gemini QC for generated-pilot takes (pilotgen_qc1.mjs, one clip per request, but
// N requests at once and straight to OpenRouter, no room log): a STRICT brief (Gemini scores generously:
// the Developer's rule, check renders yourself), and the drift check's flags count as rejects.
//   node tools/voice/pilotgen_qcp.mjs --cats a,b [--voices a,b] [--slots: the wing-slot calls to_/from_ instead] [--only voice:clip,... | @file] [--conc 6] [--out redo.txt]
// Prints PASS / REJECT per clip, a summary, and writes "voice:clip,..." to --out (the REDO list for
// pilotgen.mjs record --redo @file --salt N).

import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const CACHE = path.join(ROOT, 'sound-inbox/pilotgen');
const FLAGS = path.join(ROOT, 'sound-inbox/voice_drift/flags.json');
const argv = process.argv.slice(2);
const arg = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv[i + 1] : d;
};
const CATS = new Set(String(arg('--cats', '')).split(',').filter(Boolean));
const onlyArg = arg('--only') && String(arg('--only')).startsWith('@') ? readFileSync(String(arg('--only')).slice(1), 'utf8').trim() : arg('--only');
const ONLY = onlyArg ? new Set(String(onlyArg).split(',').filter(Boolean)) : null;
const VOICES = arg('--voices') ? String(arg('--voices')).split(',') : POOL.voices.filter((v) => v.active !== false).map((v) => v.key);
const CONC = Number(arg('--conc', 6));
const OUT = arg('--out');
const MODEL = arg('--model', 'google/gemini-3.8-flash');

function key() {
  let k = process.env.OPENROUTER_API_KEY;
  if (!k && process.platform === 'win32') {
    try {
      const out = execFileSync('reg', ['query', 'HKCU\\Environment', '/v', 'OPENROUTER_API_KEY'], { encoding: 'utf8' });
      k = out.match(/OPENROUTER_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!k) throw new Error('OPENROUTER_API_KEY is not set');
  return k;
}
const KEY = key();
let flags = {};
try {
  flags = existsSync(FLAGS) ? JSON.parse(readFileSync(FLAGS, 'utf8')) : {};
} catch {}
const flagged = (k, id) => Boolean(flags[`sound-inbox/pilotgen/${k}/${id}.wav`]);

const clips = [];
// --radio: Zero wing's variant takes instead (data/radio_lines_variants.json, audio/radio/<id>.wav)
const RADIO = argv.includes('--radio');
const SLOTS = argv.includes('--slots');
const CS = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8')).callsigns;
const VAR = RADIO ? JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines_variants.json'), 'utf8')).lines : {};
for (const [id, l] of Object.entries(VAR)) {
  const f = path.join(ROOT, 'audio/radio', `${id}.wav`);
  if (existsSync(f) && (!ONLY || ONLY.has(id))) clips.push({ key: 'radio', id, lid: id, file: f, l });
}
for (const k of RADIO ? [] : VOICES) {
  const dir = path.join(CACHE, k);
  if (!existsSync(dir)) continue;
  for (const f of readdirSync(dir).sort()) {
    const id = f.replace(/\.wav$/, '');
    if (SLOTS) {  // --slots: the wing-slot calls (to_<wing><n>_<inten> "Taka-2," / from_... "this is Taka-2"), not the lines
      const m = id.match(/^(to|from)_([a-z]+?)(\d)?_(calm|urgent|scream)$/);
      if (!m || (ONLY && !ONLY.has(`${k}:${id}`))) continue;
      const w = Object.keys(CS.wings).find((x) => x.toLowerCase() === m[2]);
      const say = w ? (CS.wings[w].say ?? w) + (m[3] ? CS.numbers.ja[Number(m[3]) - 1] : '') : CS.names[m[2]]?.say;
      if (!say) continue;
      const ja = m[1] === 'from' ? `こちら${say}` : say;
      const tags = { calm: '[calm] [focused]', urgent: '[alarmed] [shouting] [urgent]', scream: '[screaming] [panicked] [frantic]' }[m[4]];
      clips.push({ key: k, id, file: path.join(dir, f), l: { ja, en: m[1] === 'from' ? `this is ${say} (identifying herself on the radio)` : `${say}, (calling that unit by callsign, cut off before the rest of the sentence)`, tags }, slot: true });
      continue;
    }
    const lid = id.replace(/^line_/, '');
    if (!id.startsWith('line_') || !POOL.lines[lid] || (CATS.size && !CATS.has(lid.split('.')[0])) || (ONLY && !ONLY.has(`${k}:${id}`))) continue;
    clips.push({ key: k, id, lid, file: path.join(dir, f) });
  }
}

function brief(c) {
  const l = c.l ?? POOL.lines[c.lid];
  const v = c.l ? { gender: 'young female' } : POOL.voices.find((x) => x.key === c.key);
  const addr = l.to ? ' It is the BODY of an addressed line: the callsign before it was cut off, so it starts mid-sentence.' : '';
  return 'You are a strict voice-acting QC reviewer. Most takes you hear are fine, but you must catch every real fault; ' +
    'when in doubt, REJECT. Listen to the attached clip: a Japanese war game, a mech pilot on the radio (the radio filter, crackle and band-limiting are deliberate; do not reject for them). ' +
    `The speaker is a ${v?.gender ?? ''} pilot.${addr}\n\n` +
    `SCRIPT (Japanese): ${l.ja}\nMEANING: "${l.en}"\nDIRECTION: ${l.tags ?? ''}\n\n` +
    'REJECT if ANY of these: a word missing, added, swapped or misread (check against the script); unnatural or non-native Japanese pronunciation or pitch accent; ' +
    'the emotion does not match the direction (e.g. calm where it says screaming, cheerful where it says grim, flat where it says panicked); ' +
    'sleepy, slow, bored, sing-song, theatrical-cute or comic delivery where the line is not a joke; laughing or giggling where the direction does not ask for it; ' +
    'the voice sounds like a different gender or a child; glitches, garbling, robotic artefacts, a cut-off word at the start or end, long dead air, or a second voice.\n\n' +
    'Answer with exactly one line: "PASS" or "REJECT", then a few words why.';
}

async function judge(c) {
  const body = {
    model: MODEL,
    messages: [{ role: 'user', content: [{ type: 'text', text: brief(c) }, { type: 'input_audio', input_audio: { data: readFileSync(c.file).toString('base64'), format: 'wav' } }] }],
  };
  for (let attempt = 0; attempt < 4; attempt++) {
    try {
      const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
        method: 'POST',
        headers: { Authorization: `Bearer ${KEY}`, 'Content-Type': 'application/json', 'X-Title': 'pilotgen QC' },
        body: JSON.stringify(body),
      });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const j = await res.json();
      const text = j.choices?.[0]?.message?.content ?? '';
      const m = String(text).match(/\b(PASS|REJECT)\b([^\n]*)/i);
      if (m) return [m[1].toUpperCase(), m[2].trim().slice(0, 110)];
    } catch (e) {
      if (attempt === 3) return ['UNREAD', String(e).slice(0, 80)];
      await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
    }
  }
  return ['UNREAD', 'no verdict'];
}

const rejects = [];
let pass = 0;
let i = 0;
async function worker() {
  while (i < clips.length) {
    const c = clips[i++];
    let [verdict, why] = await judge(c);
    if (verdict === 'PASS' && (c.l && !c.slot ? Boolean(flags[`audio/radio/${c.id}.wav`]) : flagged(c.key, c.id))) {
      verdict = 'DRIFT';
      why = 'voice drift flag (sound-inbox/voice_drift/flags.json)';
    }
    console.log(`${verdict.padEnd(6)} ${c.key}:${c.id}  ${why}`);
    if (verdict === 'PASS') pass++;
    else rejects.push(c.l && !c.slot ? c.id : `${c.key}:${c.id}`);
  }
}
await Promise.all(Array.from({ length: CONC }, worker));
console.log(`QC ${clips.length} clips: ${pass} PASS, ${rejects.length} REDO`);
if (OUT) writeFileSync(OUT, rejects.join(','));
console.log(`REDO ${rejects.length ? rejects.join(',') : '-'}`);

// The character <-> voice registry (docs/voice_consistency.md). data/voice_sheets.json is the single source of
// truth for which ElevenLabs voice a character has; the fields the game and older tools read are MIRRORS of it:
// radio_lines.json speakers.<id>.voice, speakers.ME.voice.<key>, callsigns.voices, callsigns.persona_voices,
// callsigns.voice_settings (stability_default != 0), and the pool's voices[].name (pool:<key> sheets).
//   node tools/voice/voice_registry.mjs check            every mirror agrees, every speaker / pool voice has a
//                                                        sheet, reserved and exclusive voices stay out of the pool
//   node tools/voice/voice_registry.mjs sync             write the sheets' voices into the mirrors (targeted edits)
//   node tools/voice/voice_registry.mjs assign <sheet> <voice name> [--descriptor "[tags]"]
//                                                        recast a character: new voice, refs and print cleared
//                                                        (re-pick + build: voiceprint.py build <sheet>), then sync
// Exit code 1 when check finds an error.

import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const P = (f) => path.join(ROOT, f);
const J = (f) => JSON.parse(readFileSync(P(f), 'utf8'));
const LINE_FILES = ['data/radio_lines.json', ...['tutorial', 'story02', 'breach', 'prologue', 'weapons', 'sortie', 'flights', 'refugee', 'resupply', 'captain', 'snd', 'conduct', 'otherwing', 'wheel', 'intro'].map((f) => `data/radio_lines_${f}.json`)];

function load() {
  const S = J('data/voice_sheets.json');
  const R = J('data/radio_lines.json');
  const pool = J('data/pilot_pool.json');
  const lines = {};
  for (const f of LINE_FILES) if (existsSync(P(f))) Object.assign(lines, J(f).lines);
  return { S, R, pool, lines };
}
const sheetOfSpeaker = (S, sp) => Object.entries(S.sheets).filter(([, s]) => (s.speakers ?? []).includes(sp)).map(([id]) => id);

/** Every mirror field: [where, current value, the sheet's value]. */
function mirrors({ S, R, pool }) {
  const out = [];
  for (const [sp, d] of Object.entries(R.speakers)) {
    if (sp === 'ME') {
      for (const [k, v] of Object.entries(d.voice)) out.push({ kind: 'me', key: k, where: `speakers.ME.voice.${k}`, have: v, want: S.sheets[`ME_${k}`]?.voice, sheet: `ME_${k}` });
      continue;
    }
    const ids = sheetOfSpeaker(S, sp);
    out.push({ kind: 'speaker', key: sp, where: `speakers.${sp}.voice`, have: d.voice, want: ids.length === 1 ? S.sheets[ids[0]].voice : undefined, sheet: ids.join('+') || null });
  }
  for (const [k, v] of Object.entries(R.callsigns.voices)) {
    const ids = sheetOfSpeaker(S, k);
    out.push({ kind: 'csvoice', key: k, where: `callsigns.voices.${k}`, have: v, want: ids.length === 1 ? S.sheets[ids[0]].voice : undefined, sheet: ids.join('+') || null });
  }
  for (const [k, v] of Object.entries(R.callsigns.persona_voices ?? {})) {
    if (k.startsWith('_')) continue;
    out.push({ kind: 'persona', key: k, where: `callsigns.persona_voices.${k}`, have: v, want: S.sheets[`ME_${k}`]?.voice, sheet: `ME_${k}` });
  }
  for (const v of pool.voices) out.push({ kind: 'pool', key: v.key, where: `pilot_pool voices[${v.key}].name`, have: v.name, want: S.sheets[`pool:${v.key}`]?.voice, sheet: `pool:${v.key}` });
  return out;
}

function check() {
  const D = load();
  const { S, R, pool, lines } = D;
  const errors = [];
  const warns = [];
  for (const m of mirrors(D)) {
    if (m.want === undefined) errors.push(`${m.where}: no single sheet (${m.sheet ?? 'none'})`);
    else if (m.have !== m.want) errors.push(`${m.where} = "${m.have}" but sheet ${m.sheet} says "${m.want}" (run sync)`);
  }
  // sheets that point at nothing
  for (const [id, s] of Object.entries(S.sheets)) {
    if (id.startsWith('pool:')) {
      if (!pool.voices.some((v) => `pool:${v.key}` === id)) errors.push(`sheet ${id}: no such pool voice`);
      continue;
    }
    for (const sp of s.speakers ?? []) if (!(sp in R.speakers) && !(sp in R.callsigns.voices) && !(sp.startsWith('ME_') && (R.callsigns.persona_voices ?? {})[sp.slice(3)])) errors.push(`sheet ${id}: speaker ${sp} is not in radio_lines.json`);
    if (!s.fingerprint) warns.push(`sheet ${id} (${s.character}): no fingerprint yet (voiceprint.py build ${id})`);
    else if (!(s.refs ?? []).length) warns.push(`sheet ${id}: fingerprint without refs`);
  }
  // speakers used by any line / briefing / PA line have a sheet
  const used = new Set(Object.values(lines).map((l) => l.speaker));
  for (const l of J('data/briefing_lines.json').lines) used.add(l.speaker ?? 'KU');
  for (const l of J('data/pa_lines.json').lines) used.add(l.speaker ?? 'KU');
  for (const sp of used) if (sp && sp !== 'ME' && sheetOfSpeaker(S, sp).length !== 1) errors.push(`speaker ${sp}: ${sheetOfSpeaker(S, sp).length} sheets`);
  // reserved and exclusive voices stay out of the generated-pilot pool
  const poolNames = new Map(pool.voices.map((v) => [v.name.toLowerCase(), v]));
  for (const [key, why] of Object.entries(pool.reserved_voices ?? {})) {
    if (pool.voices.some((v) => v.key === key)) errors.push(`reserved voice ${key} is back in the pool's voices`);
    const name = String(why).split(':')[0].trim();
    if (poolNames.has(name.toLowerCase())) errors.push(`reserved voice ${name} is in the pool as ${poolNames.get(name.toLowerCase()).key}`);
    const owner = Object.entries(S.sheets).find(([, s]) => s.voice.toLowerCase() === name.toLowerCase());
    if (!owner) warns.push(`reserved voice ${name}: no sheet owns it`);
    else if (!owner[1].exclusive) errors.push(`reserved voice ${name}: its sheet ${owner[0]} must be "exclusive": true`);
  }
  for (const [id, s] of Object.entries(S.sheets)) {
    if (!s.exclusive) continue;
    const pv = poolNames.get(s.voice.toLowerCase());
    if (pv && pv.active !== false) errors.push(`${s.voice} is exclusive to ${id} (${s.character}) but ACTIVE in the pool (${pv.key})`);
    else if (pv) warns.push(`${s.voice} is exclusive to ${id} but still a retired pool entry (${pv.key}: living pilots keep it)`);
    const shared = Object.entries(S.sheets).filter(([o, t]) => o !== id && t.voice === s.voice);
    if (shared.length) errors.push(`${s.voice} is exclusive to ${id} but sheet(s) ${shared.map(([o]) => o).join(', ')} use it too`);
  }
  // one voice, several characters: fine, each with its own sheet; list them
  const byVoice = {};
  for (const [id, s] of Object.entries(S.sheets)) (byVoice[s.voice] ??= []).push(id);
  const shared = Object.entries(byVoice).filter(([, ids]) => ids.length > 1);
  // per-voice stability (callsigns.voice_settings) mirrors the sheets' stability_default
  const vs = R.callsigns.voice_settings ?? {};
  for (const [voice, ids] of Object.entries(byVoice)) {
    const defs = new Set(ids.filter((i) => !i.startsWith('pool:')).map((i) => S.sheets[i].settings?.stability_default ?? 0));
    if (defs.size > 1) warns.push(`${voice}: its sheets want different stability defaults (${[...defs]}); callsigns.voice_settings can only hold one`);
    const want = [...defs][0];
    if (defs.size === 1 && (vs[voice]?.stability ?? 0) !== want) errors.push(`callsigns.voice_settings["${voice}"].stability = ${vs[voice]?.stability ?? 0}, sheets say ${want}`);
  }
  // lines' own stability inside their sheet's tier band
  const words = S.tiers.words;
  const tierOf = (tags, inten) => {
    if (inten === 'scream') return 'scream';
    const t = String(tags ?? '').toLowerCase();
    for (const tier of ['scream', 'shout', 'urgent']) if (words[tier].some((w) => t.includes(w))) return tier;
    return inten === 'urgent' ? 'urgent' : 'calm';
  };
  let out = 0;
  for (const [id, l] of Object.entries(lines)) {
    const st = l.settings?.stability;
    if (st === undefined || l.speaker === 'ME') continue;
    const sid = sheetOfSpeaker(S, l.speaker)[0];
    const band = S.sheets[sid]?.settings?.stability?.[tierOf(l.tags, l.intensity)];
    if (band && (st < band[0] || st > band[1])) (out++, warns.push(`line ${id}: stability ${st} outside ${sid}'s band ${band}`));
  }
  for (const w of warns) console.log(`warn  ${w}`);
  for (const e of errors) console.log(`ERROR ${e}`);
  console.log(`${Object.keys(S.sheets).length} sheets, ${shared.length} voices shared by several characters (${shared.map(([v, ids]) => `${v}: ${ids.join('/')}`).join('; ')})`);
  console.log(errors.length ? `${errors.length} error(s)` : 'registry OK');
  return errors.length;
}

/** Replace the value of `"field": "<old>"` at the first occurrence after `anchor` (a regex) in a file's text. */
function editAfter(text, anchor, field, oldV, newV) {
  const a = text.search(anchor);
  if (a < 0) throw new Error(`anchor ${anchor} not found`);
  const re = new RegExp(`("${field}"\\s*:\\s*)${JSON.stringify(oldV).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`);
  const m = re.exec(text.slice(a));
  if (!m) throw new Error(`"${field}": ${JSON.stringify(oldV)} not found after ${anchor}`);
  const at = a + m.index;
  return text.slice(0, at) + m[1] + JSON.stringify(newV) + text.slice(at + m[0].length);
}
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

function sync() {
  const D = load();
  let radio = readFileSync(P('data/radio_lines.json'), 'utf8');
  let poolT = readFileSync(P('data/pilot_pool.json'), 'utf8');
  let n = 0;
  for (const m of mirrors(D)) {
    if (m.want === undefined || m.have === m.want) continue;
    if (m.kind === 'speaker') radio = editAfter(radio, new RegExp(`\\n\\s*"${esc(m.key)}": \\{\\s*\\n\\s*"name"`), 'voice', m.have, m.want);
    else if (m.kind === 'me') radio = editAfter(radio, /"ME": \{/, m.key, m.have, m.want);
    else if (m.kind === 'csvoice') radio = editAfter(radio, /"voices": \{/, m.key, m.have, m.want);
    else if (m.kind === 'persona') radio = editAfter(radio, /"persona_voices": \{/, m.key, m.have, m.want);
    else if (m.kind === 'pool') poolT = editAfter(poolT, new RegExp(`"key": "${esc(m.key)}"`), 'name', m.have, m.want);
    console.log(`  ${m.where}: ${m.have} -> ${m.want}`);
    n++;
  }
  JSON.parse(radio);
  JSON.parse(poolT);
  writeFileSync(P('data/radio_lines.json'), radio);
  writeFileSync(P('data/pilot_pool.json'), poolT);
  console.log(`${n} mirror field(s) synced`);
}

function assign(id, voice, descriptor) {
  const t = readFileSync(P('data/voice_sheets.json'), 'utf8');
  const S = JSON.parse(t);
  const s = S.sheets[id];
  if (!s) throw new Error(`no sheet ${id}`);
  // the old refs and print belong to the old voice / performance
  console.log(`${id} (${s.character}): ${s.voice} -> ${voice}; refs and fingerprint cleared: re-record, then voiceprint.py build ${id} --repick`);
  s.voice = voice;
  if (descriptor !== undefined) s.descriptor = descriptor || null;
  s.refs = [];
  delete s.fingerprint;
  // keep the file's layout: the python side owns the formatter
  writeFileSync(P('data/voice_sheets.json'), JSON.stringify(S, null, 1) + '\n');
  console.log('(run: $VP -I tools/voice/voiceprint.py reformat  to restore the compact layout)');
  sync();
}

const [cmd, ...rest] = process.argv.slice(2);
if (cmd === 'check') process.exitCode = check() ? 1 : 0;
else if (cmd === 'sync') sync();
else if (cmd === 'assign') {
  const di = rest.indexOf('--descriptor');
  const desc = di >= 0 ? rest.splice(di, 2)[1] : undefined;
  assign(rest[0], rest[1], desc);
} else console.log('usage: check | sync | assign <sheet> <voice name> [--descriptor "[tags]"]');

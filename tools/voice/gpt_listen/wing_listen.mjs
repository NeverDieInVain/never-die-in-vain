// GPT (openai/gpt-audio) listens to the wing stand-ins (tools/voice/wing_pool.mjs) as the bank plays them (the radio part,
// sound-inbox/pilotgen/<key>/line_<id>.wav) with the scene (wing_ctx.json) and the delivery asked for, and says whether it
// fits: words, pronunciation, register for the moment (a combat line must not sound bored, a calm one not shouted),
// overacting, stray noises / music / a stray syllable. -> PASS / REJECT, a score, one line; wing_listen.json in the takes' dir.
//   node tools/voice/gpt_listen/wing_listen.mjs <voice>:<id> [...]      (or --sample N --voices a,b: N lines per voice, spread)
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const argv = process.argv.slice(2);
const opt = (f, d) => { const i = argv.indexOf(f); if (i < 0) return d; const v = argv[i + 1]; argv.splice(i, 2); return v; };
const SET = opt('--set', 'wing');
const HIVE = SET !== 'wing';  // (--set hive: the hive tunnels' lines, wing_pool.mjs --set hive; no jobs named: all of them)
const OUT = path.join(ROOT, 'voice/auditions', { hive: 'hive_lines_2026-12-23', marrow: 'black_marrow_2026-12-25', wing: 'wing_pool_2026-12-21' }[SET], 'wing_listen.json');
const SAMPLE = Number(opt('--sample', 0));
const VOICES = String(opt('--voices', '')).split(',').filter(Boolean);
let key = process.env.OPENROUTER_API_KEY;
if (!key) key = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'OPENROUTER_API_KEY'], { encoding: 'utf8' }).match(/OPENROUTER_API_KEY\s+REG_\w+\s+(\S+)/)[1];
const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const ctx = JSON.parse(readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'wing_ctx.json'), 'utf8'));
const ids = Object.keys(ctx).filter((k) => k !== '_doc' && !k.startsWith('hive_') && !k.startsWith('bm_'));
const jobs = [...argv];
for (const [n, v] of VOICES.entries()) for (let k = 0; k < SAMPLE; k++) jobs.push(`${v}:${ids[(n * 7 + k * Math.floor(ids.length / SAMPLE)) % ids.length]}`);
if (HIVE && !jobs.length) for (const [id, l] of Object.entries(P.lines)) if (id.startsWith(SET === 'marrow' ? 'bm_' : 'hive_')) jobs.push(`${l.voice}:${id}`);
const out = existsSync(OUT) ? JSON.parse(readFileSync(OUT, 'utf8')) : {};
const queue = [...jobs];
await Promise.all(Array.from({ length: Number(process.env.LISTEN_JOBS ?? 4) }, async () => { for (let job; (job = queue.shift());) {
  const [vk, id] = job.split(':');
  const v = P.voices.find((x) => x.key === vk);
  const l = P.lines[id];
  const wav = path.join(ROOT, 'sound-inbox/pilotgen', vk, `line_${id}.wav`);
  if (!existsSync(wav)) { console.log(`  (no take: ${job})`); continue; }
  const prompt = `You are a Japanese voice director checking one radio line for a game about mecha pilots fighting alien BETA in 1998 Japan. The speaker is a ${v.gender} ${v.age ?? ''} pilot of the player's flight, on the radio; ${l.voice ? `the line is this pilot's own (${v.note.match(/\(([^)]*)\)/)?.[1] ?? ''})` : 'the same line is said by many different pilot voices (some are non-native speakers: judge whether it is understandable and natural enough, not perfect)'}. The clip has a radio filter on purpose.
When it plays: ${ctx[id] ?? ctx[id.split('.')[0]]}
The line (Japanese): ${l.ja}
Meaning: ${l.en}
Delivery asked for: ${l.v4_tag || '(plain, no tag)'}
Listen and judge: are the words right and understandable; does the delivery suit THIS moment (combat lines must not sound bored or flat, calm lines must not be shouted); any overacting, odd pauses, stray syllables at the start, laughs, sighs, screams, music or a cut-off ending?
Reply with ONE line only: PASS or REJECT, a score out of 10, then a short reason. Example: "PASS 8 tense and clear, right for a contact call".`;
  let text = '';
  for (let t = 0; t < 3 && !text; t++) {
    const res = await fetch('https://openrouter.ai/api/v1/chat/completions', { method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model: 'openai/gpt-audio', messages: [{ role: 'user', content: [{ type: 'text', text: prompt }, { type: 'input_audio', input_audio: { data: readFileSync(wav).toString('base64'), format: 'wav' } }] }] }) });
    const j = await res.json().catch(() => ({}));
    text = String(j.choices?.[0]?.message?.content ?? '').trim().split('\n')[0];
    if (!text) console.log(`  (${job}: ${res.status} ${JSON.stringify(j.error ?? '').slice(0, 120)})`);
  }
  const m = text.match(/^\W*(PASS|REJECT)\W+(\d+)/i);
  out[job] = { verdict: m ? m[1].toUpperCase() : '?', score: m ? Number(m[2]) : 0, note: text };
  console.log(`${(m ? m[1].toUpperCase() : '?').padEnd(7)} ${String(m ? m[2] : '?').padStart(2)}/10  ${job}  [${l.v4_tag || '-'}]  ${text.replace(/^\W*(PASS|REJECT)\W+\d+\W*/i, '')}`);
  writeFileSync(OUT, JSON.stringify(out, null, 1));
} }));
const all = jobs.map((j) => out[j]).filter(Boolean);
console.log(`${all.filter((r) => r.verdict === 'PASS').length}/${all.length} PASS, mean ${(all.reduce((a, r) => a + r.score, 0) / Math.max(1, all.length)).toFixed(1)}`);

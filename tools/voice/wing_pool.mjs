// THE WING'S STAND-INS in every pool voice (wingvoice, the Developer 2026-12-21: "Record every voice"): the pool lines
// tools/sortie/gen_wing_pool_lines.py writes (data/pilot_pool.json, one take each: hh_01_beach.a ...) recorded on eleven_v4 in
// every pool voice that has a bank (audio/pilots/<key>.json), the docs/VOICE_PROMPTING.md way: the line's Japanese (v4_say if it
// has one), its ONE GPT-picked tag, stability 0.5 (suite.mjs's recipe, as THE SEAWALL's sw_0N_* stand-ins were made).
// A "kana" voice (an English voice reading Japanese, pool voices[].kana) says the flight's callsign in hiragana (タカ -> たか),
// as its callsign clips do (pilotgen.mjs sayFor).
//
// Every take is word-checked by speech-to-text (scribe_v1) as it's made: a take that reads under MIN, renders music / a jingle,
// or runs far too long or short is re-rolled (a new seed), up to TRIES; the best one is kept and flagged if it never passed.
// Resumable: OUT/manifest.json lists every take made (voice -> line -> text, seed, secs, heard, sim, ok); a run skips those.
//
//   node tools/voice/wing_pool.mjs record [--voices a,b] [--lines id,id] [--conc 3] [--redo voice:id,...]
//   node tools/voice/wing_pool.mjs cache [--voices a,b]     the kept takes -> sound-inbox/pilotgen/<key>/line_<id>.wav (radio part chain)
//   node tools/voice/wing_pool.mjs status
// then: node tools/voice/pilotgen.mjs bank --voices <keys> --fresh line_cl_0,line_hh_0,line_in_0,line_ic_0,line_ic_hit_me,line_lc_0,line_sk_0
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { biquad, pcm16ToFloat, readWav, trim, voxPart, writeWav } from '../gpt-room/audiofx.mjs';
import { seedOf } from './carrier_lib.mjs';
import { v4Ja } from './v4_text.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
// --set hive: the hive tunnels' lines (2026-12-23, scripts/hive_lines.gd): each voice its own words (a line's "voice": hive_vibe.tsf_m1),
// 4 a voice, each clip's level matched on its own (a hushed line sits far under a contact call at one drive).
const SETS = { wing: ['wing_pool_2026-12-21', ['cl_0', 'hh_0', 'in_0', 'ic_0', 'ic_hit_me', 'lc_0', 'sk_0']], hive: ['hive_lines_2026-12-23', ['hive_']], marrow: ['black_marrow_2026-12-25', ['bm_']], builder: ['builder_pilots_2026-12-28', ['pl_']] };  // (builder: the MISSION BUILDER's PILOT SAYS, scripts/pilot_says.gd)
const MIN = 0.85;  // (on the homophone-folded text: SAME below)
const TRIES = 3;
const argv = process.argv.slice(2);
const opt = (f, d) => { const i = argv.indexOf(f); if (i < 0) return d; const v = argv[i + 1]; argv.splice(i, 2); return v; };
const CONC = Number(opt('--conc', 3));
const VOICES = opt('--voices', '');
const LINES = opt('--lines', '');
const REDO = new Set(String(opt('--redo', '')).split(',').filter(Boolean));
const SET = opt('--set', 'wing');
const [cmd] = argv;
const OUT = path.join(ROOT, 'voice/auditions', SETS[SET][0]);
const MAN = path.join(OUT, 'manifest.json');
const PREFIXES = SETS[SET][1];
const NOT_LEVEL = Object.values(SETS).flatMap((x) => x[1]);  // (bankLevel: never these sets' own clips)
let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) KEY = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];

const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const ids = Object.keys(P.lines).filter((k) => PREFIXES.some((p) => k.startsWith(p)) && (!LINES || LINES.split(',').includes(k)));
// every pool voice with a bank (a voice with none, leira / romaco / aki, is never drawn: PilotGen.voice_ready)
const says = (v, id) => !P.lines[id].voice || P.lines[id].voice === v.key;
const voices = P.voices.filter((v) => ids.some((id) => says(v, id)) && existsSync(path.join(ROOT, 'audio/pilots', `${v.key}.json`)) && (!VOICES || VOICES.split(',').includes(v.key)));
const KANA = JSON.parse(readFileSync(path.join(ROOT, 'tools/voice/wing_pool_kana.json'), 'utf8'));
const man = existsSync(MAN) ? JSON.parse(readFileSync(MAN, 'utf8')) : {};
const saveMan = () => { writeFileSync(MAN + '.tmp', JSON.stringify(man, null, 1)); renameSync(MAN + '.tmp', MAN); };

let VIDS = null;
async function voiceId(v) {
  if (v.voice_id) return v.voice_id;
  VIDS ??= (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': KEY } })).json()).voices;
  const f = VIDS.find((x) => x.name.toLowerCase().startsWith(v.name.toLowerCase()));
  if (!f) throw new Error(`no voice ${v.name}`);
  return f.voice_id;
}

/** What's sent: "[tag] 日本語" (v4_text.mjs's restraint: one ！ at the end, a quiet line's … tail as written in v4_say). */
function textFor(v, l, say = null) {
  let ja = v4Ja(say ?? l.v4_say ?? l.ja, !!l.v4_loud);
  if (v.kana) ja = ja.replace(/タカ・ワン/g, 'たか・わん').replace(/タカ/g, 'たか');
  return l.v4_tag ? `${l.v4_tag} ${ja}` : ja;
}

async function retrying(fn, what) {
  for (let a = 0; ; a++) {
    const r = await fn().catch((e) => ({ ok: false, status: 0, text: async () => String(e) }));
    if (r.ok) return r;
    const why = `${r.status} ${(await r.text()).slice(0, 200)}`;
    if (a >= (r.status === 429 || r.status >= 500 || r.status === 0 ? 30 : 2)) throw new Error(`${what}: ${why}`);
    await new Promise((z) => setTimeout(z, Math.min(2500 * (a + 1), 20000) + Math.random() * 1500));
  }
}

async function tts(vid, text, seed) {
  const body = { text, model_id: 'eleven_v4', voice_settings: { stability: 0.5, similarity_boost: 0.75 }, seed };
  const r = await retrying(() => fetch(`https://api.elevenlabs.io/v1/text-to-speech/${vid}?output_format=pcm_24000`, {
    method: 'POST', headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' }, body: JSON.stringify(body) }), 'tts');
  return trim(pcm16ToFloat(Buffer.from(await r.arrayBuffer())));
}

async function stt(x) {
  const r = await retrying(() => {
    const f = new FormData();
    f.append('model_id', 'scribe_v1');
    f.append('language_code', 'jpn');
    f.append('tag_audio_events', 'true');
    f.append('file', new Blob([writeWav(x)], { type: 'audio/wav' }), 'take.wav');
    return fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: f });
  }, 'stt');
  return String((await r.json()).text ?? '');
}

// (suite_stt.mjs's measure: characters in common after dropping punctuation, small kana and long marks; first the same sound
// written the same way on both sides: katakana as hiragana, and the homophones scribe writes for these lines' names and terms,
// 紫電 for しでん, 鷹 for タカ, 前期 / 戦姫 for 全機, β for ベータ...)
const SAME = [[/紫電|市電/g, 'しでん'], [/鷹|TAKA|Taka|taka/g, 'たか'], [/全機|前期|戦姫|全騎|戦騎|戦記|善機|全基/g, 'ぜんき'], [/BETA|β|Beta|ベータ/g, 'べーた'],
  [/一機|一騎|1機|一気|一輝/g, 'いっき'], [/一体|いったい/g, 'いったい'], [/国原/g, 'くにはら'], [/上岡|神岡|上丘/g, 'かみおか'], [/海神/g, 'わだつみ'],
  [/跳躍/g, 'ちょうやく'], [/平原/g, 'へいげん'], [/汚れ/g, 'よごれ'], [/1分|一分/g, 'いっぷん'], [/2000|2,000|二千/g, 'にせん'], [/遮蔽網|遮蔽も|射兵も|社兵も|差兵も|しゃへいもう|しゃへいも/g, 'しゃへいもう'], [/ワン/g, 'わん'], [/光線級|交戦級|高線級|高戦級|高専級|こうせん級|光線きゅう/g, 'こうせんきゅう'], [/姿/g, 'すがた'], [/入り口/g, '入口'],
  [/見惚れ/g, '見とれ'], [/片付/g, '片づ'], [/出来上が/g, 'できあが'], [/寄せ付け/g, '寄せつけ'], [/のとおり/g, 'の通り'], [/もの/g, '物']];
const kanaH = (s) => [...s].map((c) => (c >= 'ァ' && c <= 'ヶ' ? String.fromCharCode(c.charCodeAt(0) - 0x60) : c)).join('');
const canon = (s) => SAME.reduce((t, [a, b]) => t.replace(a, b), String(s));
const norm = (s) => kanaH(canon(String(s).replace(/\[[^\]]*\]/g, ''))).replace(/[\s、。，．,.!！?？~〜ー―‐\-…・「」『』（）()ぁぃぅぇぉっゃゅょ]/g, '');
function sim(a, b) {
  const A = [...norm(a)];
  const B = [...norm(b)];
  const used = new Array(B.length).fill(false);
  let hit = 0;
  for (const c of A) { const i = B.findIndex((x, j) => !used[j] && x === c); if (i >= 0) { used[i] = true; hit++; } }
  return hit / Math.max(A.length, B.length, 1);
}

/** Why a take is no good ('' = fine): a misread, music / a jingle, or a length far off the line's. */
function judge(l, sent, heard, secs) {
  const s = Math.max(sim(sent, heard), sim(l.ja, heard), sim(l.v4_say ?? '', heard));
  const n = [...norm(l.ja)].length;
  const why = [];
  if (s < MIN) why.push(`sim ${s.toFixed(2)}`);
  if (/音楽|♪|music|jingle|チャイム|ビープ|beep/i.test(heard)) why.push('music');
  // (scribe marks a sound, a sigh, a laugh, as [ため息] / (笑): v4 added it, the line has none)
  const ev = heard.match(/\[[^\]]*\]|\([^)]*\)|（[^）]*）/);
  if (ev) why.push(`event ${ev[0]}`);
  const pauses = (l.ja.match(/……/g) ?? []).length;  // (a …… is a held beat: ~0.8 s)
  if (secs > 1.6 + n * 0.22 + pauses * 0.8) why.push(`long ${secs.toFixed(1)}s`);
  if (secs < 0.25 + n * 0.05) why.push(`short ${secs.toFixed(1)}s`);
  return { s: +s.toFixed(2), why: why.join(', ') };
}

async function record() {
  mkdirSync(OUT, { recursive: true });
  const jobs = [];
  for (const v of voices) for (const id of ids) if (says(v, id)) if (REDO.has(`${v.key}:${id}`) || !man[v.key]?.[id]) jobs.push([v, id]);
  console.log(`${voices.length} voices x ${ids.length} lines: ${jobs.length} takes to make (${CONC} at a time)`);
  let next = 0;
  let done = 0;
  let rerolls = 0;
  let flagged = 0;
  const t0 = Date.now();
  await Promise.all(Array.from({ length: CONC }, async () => {
    while (next < jobs.length) {
      const [v, id] = jobs[next++];
      const l = P.lines[id];
      const vid = await voiceId(v);
      const redo = REDO.has(`${v.key}:${id}`) ? `r${Date.now() % 100000}` : '';
      let best = null;
      for (let k = 0; k < TRIES; k++) {
        const seed = seedOf(`${v.key}${id}${k}${redo}`);
        // (a kana voice's re-roll reads the line all in hiragana: an English voice misreads kanji, 左 as "sori"; any voice's
        // last try does too: v4 itself read 被弾 as "hataga" once)
        const sent = textFor(v, l, (v.kana && k > 0) || k === TRIES - 1 ? KANA[id] ?? null : null);
        let x;
        let heard;
        try {
          x = await tts(vid, sent, seed);
          heard = await stt(x);
        } catch (e) {
          console.log(`ERR ${v.key} ${id}: ${e.message}`);
          break;
        }
        const secs = x.length / 24000;
        const j = judge(l, sent, heard, secs);
        const take = { x, seed, sent, secs: +secs.toFixed(2), heard, sim: j.s, why: j.why, roll: k };
        if (!best || (!take.why && best.why) || (!!take.why === !!best.why && take.sim > best.sim)) best = take;
        if (!take.why) break;
        rerolls++;
        console.log(`  reroll ${v.key} ${id} #${k}: ${take.why} (heard ${heard})`);
      }
      if (!best) continue;
      mkdirSync(path.join(OUT, v.key), { recursive: true });
      writeFileSync(path.join(OUT, v.key, `${id}.wav`), writeWav(best.x));
      (man[v.key] ??= {})[id] = { text: best.sent, seed: best.seed, roll: best.roll, secs: best.secs, heard: best.heard, sim: best.sim, ok: !best.why, why: best.why || undefined };
      if (best.why) { flagged++; console.log(`FLAG ${v.key} ${id}: ${best.why} (heard ${best.heard})`); }
      if (++done % 20 === 0) {
        saveMan();
        const rate = done / ((Date.now() - t0) / 60000);
        console.log(`  ${done}/${jobs.length} (${rate.toFixed(1)}/min, ~${((jobs.length - done) / rate).toFixed(0)} min left; ${rerolls} rerolls, ${flagged} flagged)`);
      }
    }
  }));
  saveMan();
  console.log(`done: ${done} takes, ${rerolls} rerolls, ${flagged} flagged`);
}

// The bank's level: a voice's new lines are matched to the lines it already says (median speech level, 50 ms frames over
// -45 dBFS, as the bank plays them: 8 kHz, lowpassed) by the radio chain's drive (voxPart's wear: more saturation, the peak
// stays CALL_PEAK), within 1 dB; an older v3 voice's yelled takes sit up to 3 dB over a v4 [tense] line at wear 0.7.
function speech(x, rate) {
  const f = Math.round(rate * 0.05);
  const v = [];
  for (let i = 0; i + f <= x.length; i += f) {
    let s = 0;
    for (let j = i; j < i + f; j++) s += x[j] * x[j];
    const d = 10 * Math.log10(s / f + 1e-12);
    if (d > -45) v.push(d);
  }
  v.sort((a, b) => a - b);
  return v.length ? v[Math.floor(v.length / 2)] : -99;
}
const median = (a) => { const b = [...a].sort((x, y) => x - y); return b[Math.floor(b.length / 2)]; };
const asBanked = (x) => { let y = x; for (let n = 0; n < 3; n++) y = biquad(y, 'lowpass', 8000 * 0.43, 0.7); return y; };
function bankLevel(key) {
  const j = JSON.parse(readFileSync(path.join(ROOT, 'audio/pilots', `${key}.json`), 'utf8'));
  const buf = readFileSync(path.join(ROOT, 'audio/pilots', `${key}.wav`));
  let at = 12;
  let data = null;
  while (at + 8 <= buf.length) {
    const id = buf.toString('ascii', at, at + 4);
    const n = buf.readUInt32LE(at + 4);
    if (id === 'data') data = buf.subarray(at + 8, at + 8 + n);
    at += 8 + n + (n & 1);
  }
  const lv = [];
  for (const [id, [a, n]] of Object.entries(j.clips)) {
    if (!id.startsWith('line_') || NOT_LEVEL.some((p) => id.startsWith(`line_${p}`))) continue;
    const x = new Float32Array(n);
    for (let i = 0; i < n; i++) x[i] = (data[a + i] - 128) / 127;
    lv.push(speech(x, j.rate));
  }
  return lv.length ? median(lv) : null;
}
// (pilotgen.mjs's: a pool voice's "tempo", its takes sped up, pitch kept)
function atempo(x, f) {
  const dir = path.join(OUT, '_tmp');
  mkdirSync(dir, { recursive: true });
  const i = path.join(dir, `t${process.pid}_in.wav`);
  const o = path.join(dir, `t${process.pid}_out.wav`);
  writeFileSync(i, writeWav(x));
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', i, '-af', `atempo=${f}`, '-ar', '24000', '-ac', '1', o]);
  return readWav(readFileSync(o));
}

function cache() {
  let n = 0;
  for (const v of voices) {
    const dir = path.join(ROOT, 'sound-inbox/pilotgen', v.key);
    mkdirSync(dir, { recursive: true });
    const have = ids.filter((id) => man[v.key]?.[id] && !man[v.key][id].dropped && existsSync(path.join(OUT, v.key, `${id}.wav`)));
    if (!have.length) continue;
    const dry = Object.fromEntries(have.map((id) => {
      const x = readWav(readFileSync(path.join(OUT, v.key, `${id}.wav`)));
      return [id, v.tempo ? atempo(x, v.tempo) : x];
    }));
    const target = bankLevel(v.key);
    const sample = have.filter((_, k) => k % 3 === 0);
    if (SET !== 'wing') {
      for (const id of have) {
        const seed = seedOf(`${v.key}line_${id}`);
        const at = (w) => speech(asBanked(voxPart(dry[id], { wear: w, seed })), 24000);
        let wear = 0.7;
        for (let k = 0; k < 8 && target != null && Math.abs(target - at(wear)) > 0.5; k++) wear = Math.min(1.8, Math.max(0.3, wear + (target - at(wear)) / 5));
        const gainDb = target == null ? 0 : Math.max(-3, Math.min(1.3, target - at(wear)));
        const y = voxPart(dry[id], { wear, seed });
        for (let i = 0; i < y.length; i++) y[i] *= 10 ** (gainDb / 20);
        const got = speech(asBanked(y), 24000);
        man[v.key][id].level = { bank: +target.toFixed(1), new: +got.toFixed(1), wear: +wear.toFixed(2), gain_db: +gainDb.toFixed(1) };
        console.log(`${v.key} ${id} bank ${target.toFixed(1)} new ${got.toFixed(1)} (${(got - target).toFixed(1)}) wear ${wear.toFixed(2)} gain ${gainDb.toFixed(1)}`);
        writeFileSync(path.join(dir, `line_${id}.wav`), writeWav(y));
        n++;
      }
      continue;
    }
    const lvl = (w) => median(sample.map((id) => speech(asBanked(voxPart(dry[id], { wear: w, seed: 1 })), 24000)));
    let wear = 0.7;
    if (target != null) {
      for (let k = 0; k < 6; k++) {
        const d = target - lvl(wear);
        if (Math.abs(d) <= 0.5) break;
        wear = Math.min(1.8, Math.max(0.3, wear + d / 5));  // (about 5 dB per 1.0 of wear here)
      }
    }
    let got = lvl(wear);
    // (still short at the most drive: the whole part up, to at most 0.99 peak from voxPart's 0.85, 1.3 dB)
    const gainDb = target != null && target - got > 0.5 ? Math.min(target - got, 1.3) : 0;
    got += gainDb;
    const g = 10 ** (gainDb / 20);
    (man._level ??= {})[v.key] = { bank: target == null ? null : +target.toFixed(1), new: +got.toFixed(1), wear: +wear.toFixed(2), gain_db: +gainDb.toFixed(1) };
    console.log(`${v.key.padEnd(10)} bank ${target?.toFixed(1)} dB, new ${got.toFixed(1)} dB at wear ${wear.toFixed(2)}${gainDb ? ` +${gainDb.toFixed(1)} dB` : ''}${v.tempo ? ` (tempo ${v.tempo})` : ''}`);
    for (const id of have) {
      // (suite_to_pool.mjs's chain: the radio part, the clip's own seed)
      const y = voxPart(dry[id], { wear, seed: seedOf(`${v.key}line_${id}`) });
      if (gainDb) for (let i = 0; i < y.length; i++) y[i] *= g;
      writeFileSync(path.join(dir, `line_${id}.wav`), writeWav(y));
      n++;
    }
  }
  saveMan();
  console.log(`${n} clips into sound-inbox/pilotgen`);
}

// rescore: the manifest's takes judged again from what STT heard (no API calls), e.g. after MIN or SAME changed; prints the
// takes that no longer pass as voice:id for --redo
function rescore() {
  const bad = [];
  for (const v of voices) for (const id of ids) {
    const m = man[v.key]?.[id];
    if (!m) continue;
    const j = judge(P.lines[id], m.text, m.heard, m.secs);
    m.sim = j.s;
    m.ok = !j.why;
    m.why = j.why || undefined;
    if (j.why) bad.push(`${v.key}:${id}`);
  }
  saveMan();
  console.log(`${bad.length} takes fail now`);
  console.log(bad.join(','));
}

function status() {
  let tot = 0;
  let ok = 0;
  for (const v of voices) {
    const m = man[v.key] ?? {};
    const have = ids.filter((i) => m[i]);
    tot += have.length;
    ok += have.filter((i) => m[i].ok).length;
    const bad = have.filter((i) => !m[i].ok);
    console.log(`${v.key.padEnd(10)} ${String(have.length).padStart(3)}/${ids.length}  ${bad.length ? 'flagged ' + bad.join(',') : ''}`);
  }
  console.log(`total ${tot}/${voices.length * ids.length}, ${ok} passed STT`);
}

if (cmd === 'record') await record();
else if (cmd === 'cache') cache();
else if (cmd === 'status') status();
else if (cmd === 'rescore') rescore();
else console.log('usage: record [--voices a,b] [--lines id,id] [--conc 3] [--redo voice:id] | cache [--voices a,b] | status');

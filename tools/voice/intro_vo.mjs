// The intro's spoken scenes (data/intro/*.json, scripts/story_dialogue.gd): every line with a "vo" id, recorded in
// Japanese (its "ja") in the speaker's voice (CAST below), dry (a room, not a radio; the RADIO speaker gets the radio
// chain), levelled, written as audio/intro/<vo>.ogg. Lines with {onee_ja} get two takes, <vo>_onee and <vo>_onii
// (StoryDialogue picks by the player's body). A take whose length is far off its text's is re-rolled (twice at most).
//   node tools/voice/intro_vo.mjs [--force] [--only <talk>] [vo ...]
import { v4Ja, v4Text } from './v4_text.mjs';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pcm16ToFloat, trim, vox, normalise } from '../gpt-room/audiofx.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const FORCE = argv.includes('--force');
const oi = argv.indexOf('--only');
const ONLY = oi >= 0 ? argv[oi + 1] : null;
const si = argv.indexOf('--salt');
const SALT = si >= 0 ? argv[si + 1] : '';  // --salt N: fresh takes (a new seed) of the ids given
const IDS = argv.filter((a, i) => !a.startsWith('--') && argv[i - 1] !== '--only' && argv[i - 1] !== '--salt');

// who -> [ElevenLabs voice, default v3 tags, stability]
const CAST = {
  kurenai: ['jJH9j1J5pEC0SFXDPiIE', '', 0.5, 'v4'],  // Kurenai 1 (our designed voice) on eleven_v4 (2026-12-12 recast: Chihiro -> Kurenai 1; 2026-11-19 Matilda -> Chihiro)
  yashiro: ['Yashiro (Kinako)', '[warm] [clear]', 0.5],
  kagari: ['Bella', '[calm] [warm]', 0.4],
  tsukikage: ['Jessica', '[deadpan] [dry]', 0.4],
  hayabusa: ['Laura', '[playful] [fast]', 0.3],
  shirasagi: ['Yashiro (Saori)', '[elegant] [polite]', 0.45],
  kogarashi: ['Hana (Irohauta)', '[energetic] [loud]', 0.3],
  ibuki: ['Morishita (Fumi)', '[warm] [cheerful]', 0.45],
  shigure: ['Hana (Sumire)', '[nervous] [quiet]', 0.35],
  mum: ['Yashiro (Popo)', '[warm] [worried]', 0.45],
  dad: ['Kuze (Henry)', '[warm] [gruff]', 0.45],
  sib: ['Kenta (Toru)', '[excited] [childlike]', 0.35],
  driver: ['Driver (Kansai)', '[gruff] [friendly]', 0.45],
  radio: ['Anchor (Chihiro)', '[calm] [newsreader]', 0.6],
};
for (const [k, v] of Object.entries(JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8')).callsigns.voices)) {
  if (k.startsWith('ME_')) CAST[`me_${k.slice(3)}`] = [v, k === 'ME_deep' ? '[young] [light] [friendly]' : '[natural] [lively]', 0.4];  // (the player's own, off the radio)
  if (k.startsWith('ME_tsf_')) CAST[`me_${k.slice(3)}`] = [v, '', 0.5, 'v4'];  // (the designed TSF pilot voices: eleven_v4, no tag, 2026-11-20)
}

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const voices = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
const voiceId = (name) => {
  if (/^[A-Za-z0-9]{20}$/.test(String(name))) return name;  // a raw voice id (a library voice not saved to the account)
  const v = voices.find((x) => x.name.toLowerCase().startsWith(String(name).toLowerCase()));
  if (!v) throw new Error(`no voice ${name}`);
  return v.voice_id;
};
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;

// every voiced line in every talk (choices' "then" too; the quiz's questions)
const jobs = [];
const walk = (talk, lines) => {
  for (const l of lines ?? []) {
    if (l.choice) for (const o of l.choice) {
      walk(talk, o.then);
      // your own reply: a take in each of the four player voices (<vo>_<voice>.ogg; "(Say nothing.)" has none)
      if (o.vo && o.ja) for (const v of Object.keys(CAST).filter((c) => c.startsWith('me_')).map((c) => c.slice(3))) jobs.push({ talk, who: `me_${v}`, vo: `${o.vo}_${v}`, ja: o.say ?? o.ja });
    }
    if (!l.vo || !l.who || !l.ja) continue;
    const sayit = l.say ?? l.ja;  // ("say": the reading: military times as spoken, no stage notes)
    const tags = l.tags ?? (/（小声で）/.test(l.ja) ? '[whispering]' : undefined);
    const variants = sayit.includes('{onee_ja}') ? [['_onee', 'お姉ちゃん'], ['_onii', 'お兄ちゃん']] : [['', null]];
    for (const [suf, word] of variants) jobs.push({ talk, who: l.who, vo: l.vo + suf, ja: word ? sayit.replaceAll('{onee_ja}', word) : sayit, ja0: (l.v4_say ?? l.ja).replaceAll('{onee_ja}', word ?? ''), tags, v4_tag: l.v4_tag });  // (v4_tag: GPT's delivery pick for the scene, 2026-12-12)  // (v4_say: a reading v4 needs, e.g. military times)
  }
};
for (const f of readdirSync(path.join(ROOT, 'data/intro'))) {
  if (!f.endsWith('.json') || f === 'speakers.json') continue;
  const talk = f.replace('.json', '');
  if (ONLY && talk !== ONLY) continue;
  const d = JSON.parse(readFileSync(path.join(ROOT, 'data/intro', f), 'utf8'));
  walk(talk, d.lines);
  for (const q of d.questions ?? []) { walk(talk, q.ask); walk(talk, q.right); walk(talk, q.wrong); }
  walk(talk, d.close);
}
const OUT = path.join(ROOT, 'audio/intro');
mkdirSync(OUT, { recursive: true });
const todo = jobs.filter((j) => (!IDS.length || IDS.includes(j.vo)) && (FORCE || !existsSync(path.join(OUT, `${j.vo}.ogg`))) && CAST[j.who]);
console.log(`${todo.length} of ${jobs.length} takes to record`);

async function take(j, salt) {
  const [voice, tags, stab, model] = CAST[j.who];
  // a v4 cast (docs/VOICE_PROMPTING.md): one tag and the real Japanese
  const text = model === 'v4' ? (j.v4_tag !== undefined ? `${j.v4_tag} ${v4Ja(j.ja0 ?? j.ja, false)}`.trim() : v4Text(j.tags ?? '', j.ja0 ?? j.ja)) : `${j.tags ?? tags} ${j.ja}`;
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId(voice)}?output_format=pcm_24000`, {
      method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ text, model_id: model === 'v4' ? 'eleven_v4' : 'eleven_v3', voice_settings: { stability: stab, similarity_boost: 0.75 }, seed: seedOf(j.vo + salt) }),
    });
    if (res.ok) return trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
    if (attempt >= (res.status === 429 ? 10 : 3) || (res.status !== 429 && res.status < 500)) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
  }
}

function writeOgg(x, out) {
  const dir = mkdtempSync(path.join(os.tmpdir(), 'ivo-'));
  const a = path.join(dir, 'in.f32');
  writeFileSync(a, Buffer.from(x.buffer, x.byteOffset, x.byteLength));
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'f32le', '-ar', '24000', '-ac', '1', '-i', a, '-c:a', 'libvorbis', '-q:a', '5', out]);
  rmSync(dir, { recursive: true, force: true });
}
import { mkdtempSync } from 'node:fs';

// Japanese reads ~7-9 characters a second; a take far outside 0.06-0.32 s per character (a hallucinated tail, a skip)
// is re-rolled with a new seed.
let n = 0;
const queue = [...todo];
async function worker() {
  while (queue.length) {
    const j = queue.shift();
    let best = null;
    for (let k = 0; k < 3; k++) {
      const x = await take(j, SALT + (k ? `~${k}` : ''));
      const per = x.length / 24000 / [...j.ja].length;
      best = x;
      if (per > 0.06 && per < 0.32) break;
      console.log(`  re-roll ${j.vo}: ${per.toFixed(3)} s/char`);
    }
    const wet = j.who === 'radio' ? normalise(vox(best, { wear: 0.5, hiss: 0.4, seed: seedOf(j.vo) }), 0.9) : normalise(best, 0.9);
    writeOgg(wet, path.join(OUT, `${j.vo}.ogg`));
    n++;
    console.log(`[${n}/${todo.length}] ${j.vo} (${j.who}) ${(best.length / 24000).toFixed(1)} s`);
  }
}
await Promise.all([worker(), worker(), worker()]);
console.log('done');

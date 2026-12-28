// THE SEAWALL's street shouting (the Developer 2026-11-13: "do you have lots of ambient background screams and shouting as this stage
// progresses": the screams were there, no voices): civilians and police shouting in Japanese in the streets as the city falls,
// heard round you from the breach on (scripts/seawall_site.gd _shouts_tick). ElevenLabs v3, a few anonymous Japanese voices,
// one take each; then the street: civilians a little distance and a hard street echo, the police through a megaphone's horn.
//   node tools/voice/city_shouts.mjs [--force] [id ...]   ->  audio/sfx/city_shout_<id>.wav (convert to ogg after)

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { biquad, hall, horn, normalise, pcm16ToFloat, trim, writeWav } from '../gpt-room/audiofx.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const FORCE = argv.includes('--force');
const ids = argv.filter((a) => !a.startsWith('--'));
const OUT = path.join(ROOT, 'audio/sfx');
mkdirSync(OUT, { recursive: true });

// [id, voice, kind ("civ" | "police"), text (v3 tags first)]
export const SHOUTS = [
  ['c01', 'Cry (Hiro)', 'civ', '[shouting] [panicked] 早く！早く逃げろ！'],
  ['c02', 'Cry (Ritsuto)', 'civ', '[shouting] [terrified] こっちだ！こっちに来い！急げ！'],
  ['c03', 'Anchor (Tomo)', 'civ', '[screaming] [desperate] 美咲！美咲、どこなの！？'],
  ['c04', 'Army (Shimura)', 'civ', '[shouting] [angry] 押すな！押すなって言ってるだろ！'],
  // (c05, a woman's plea for help: dropped, every take had a laugh in it by Gemini's ear, 3 voices)
  ['c06', 'Army (Chosuke)', 'civ', '[shouting] [panicked] 走れ！止まるな、走れ！'],
  ['c07', 'KT Rina', 'civ', '[screaming] [terrified] 来ないで！嫌、来ないで！'],
  ['c08', 'Army (Ryusei)', 'civ', '[shouting] [desperate] バスはどこだ！？バスは！'],
  ['c09', 'Cry (Hiro)', 'civ', '[shouting] [frantic] 子供が先だ！子供を通してやれ！'],
  ['c10', 'Anchor (Chihiro)', 'civ', '[screaming] [panicked] お母さん！お母さん、手を離さないで！'],
  ['c11', 'Cry (Ritsuto)', 'civ', '[shouting] [terrified] 壁が…壁が破られた！逃げろ！'],
  ['c12', 'KT Suisen', 'civ', '[screaming] [hysterical] いや！いやああ！'],
  ['p01', 'Army (Takamasa)', 'police', '[shouting] [urgent] 落ち着いて！押さないで！バスはこちらです！'],
  ['p02', 'Army (Ryu)', 'police', '[shouting] [urgent] 高速道路へ！南へ向かってください！止まらないで！'],
  ['p03', 'Army (PapaJi)', 'police', '[shouting] [commanding] 道を空けろ！車は捨てて、走れ！'],
  ['p04', 'Army (Takamasa)', 'police', '[shouting] [desperate] 下がれ！建物から離れろ！'],
];

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const voices = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;

// The street: civilians a little off, a hard echo off the buildings; the police through a megaphone, the same street.
function street(x, kind, seed) {
  let y = x;
  if (kind === 'police') {
    y = biquad(y, 'highpass', 420, 0.8);
    y = biquad(y, 'lowpass', 3600, 0.8);
    y = horn(y, 0.85, seed);
  } else {
    y = biquad(y, 'highpass', 160, 0.7);
    y = biquad(y, 'lowpass', 6500, 0.7);
  }
  y = hall(y, { size: 1.1, decay: 0.8, damp: 0.5, wet: kind === 'police' ? 0.35 : 0.28, predelay: 0.05, echoes: true, tail: 1.6 });
  return normalise(y, 0.85);
}

for (const [id, voiceName, kind, text] of SHOUTS) {
  if (ids.length && !ids.includes(id)) continue;
  const out = path.join(OUT, `city_shout_${id}.wav`);
  if (!FORCE && existsSync(out)) continue;
  const v = voices.find((x) => x.name === voiceName);
  if (!v) throw new Error(`no voice ${voiceName}`);
  let res;
  for (let attempt = 0; ; attempt++) {
    res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${v.voice_id}?output_format=pcm_24000`, {
      method: 'POST',
      headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ text, model_id: 'eleven_v3', language_code: 'ja', voice_settings: { stability: 0.0, similarity_boost: 0.7, style: 1.0 }, seed: seedOf(id + (process.env.SALT ?? '')) }),
    });
    if (res.ok || attempt >= 3 || (res.status !== 429 && res.status < 500)) break;
    await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
  }
  if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
  const dry = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
  const wet = street(dry, kind, seedOf(id));
  writeFileSync(out, writeWav(wet));
  console.log(`  ${id} (${(wet.length / 24000).toFixed(2)} s, ${voiceName})`);
}

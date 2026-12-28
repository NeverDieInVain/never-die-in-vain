// Records a news script (data/cutscenes/news/script.json) as ONE continuous take: every segment read in
// order by the same voice in one ElevenLabs request (with character timestamps), so the anchor's pitch, pace
// and mood stay one performance. Splitting: tools/voice/news_split.py.
//   node tools/voice/news_take.mjs [script.json] [seed=1] [out_dir=sound-inbox/news]  -> <out_dir>/take<seed>.wav + .json
// (the VOICE env var overrides the script's "voice": VOICE="Yashiro (Kei)" for an audition; the script's "model", default eleven_v3)
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const scriptPath = process.argv[2] ?? 'data/cutscenes/news/script.json';
const seed = Number(process.argv[3] ?? 1);
const sc = JSON.parse(fs.readFileSync(scriptPath, 'utf8'));
if (process.env.VOICE) sc.voice = process.env.VOICE;
const list = await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json();
const voice = list.voices.find((v) => v.name.toLowerCase().startsWith(sc.voice.toLowerCase()));
if (!voice) throw new Error(`no voice ${sc.voice}`);
let text = '';
const spans = [];
for (const s of sc.segments) {
  if (text) text += '\n\n';
  const a = text.length;
  text += s.tag ? `${s.tag} ${s.text}` : s.text;  // (no tag: the text alone, never "undefined" in front of it)
  spans.push({ id: s.id, start: a, end: text.length });
}
const body = { text, model_id: sc.model ?? 'eleven_v3', seed, voice_settings: { stability: sc.stability ?? 0.5, similarity_boost: 0.7 } };
const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice.voice_id}/with-timestamps?output_format=pcm_24000`, {
  method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
if (!res.ok) throw new Error(`tts ${res.status}: ${await res.text()}`);
const j = await res.json();
const pcm = Buffer.from(j.audio_base64, 'base64');
const dir = process.argv[4] ?? 'sound-inbox/news';  // (an out dir: other one-take scripts, e.g. a character's lecture samples)
fs.mkdirSync(dir, { recursive: true });
const hdr = Buffer.alloc(44);
hdr.write('RIFF', 0); hdr.writeUInt32LE(36 + pcm.length, 4); hdr.write('WAVE', 8); hdr.write('fmt ', 12);
hdr.writeUInt32LE(16, 16); hdr.writeUInt16LE(1, 20); hdr.writeUInt16LE(1, 22); hdr.writeUInt32LE(24000, 24);
hdr.writeUInt32LE(48000, 28); hdr.writeUInt16LE(2, 32); hdr.writeUInt16LE(16, 34); hdr.write('data', 36); hdr.writeUInt32LE(pcm.length, 40);
fs.writeFileSync(path.join(dir, `take${seed}.wav`), Buffer.concat([hdr, pcm]));
fs.writeFileSync(path.join(dir, `take${seed}.json`), JSON.stringify({ voice: voice.name, model: body.model_id, seed, text, spans, alignment: j.alignment ?? null }, null, 1));
console.log(`wrote ${dir}/take${seed}.wav (${(pcm.length / 48000).toFixed(1)} s, ${text.length} chars)`);

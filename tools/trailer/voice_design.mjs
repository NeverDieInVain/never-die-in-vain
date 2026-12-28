// Trailer v4: design a new ElevenLabs voice (Voice Design, eleven_ttv_v3) for the battle cry.
//   node tools/trailer/voice_design.mjs previews <out_dir> <tag> "<description>" "<sample text, 100+ chars>"
//        -> <out_dir>/<tag>_p<k>.mp3 + <tag>.json (the generated voice ids)
//   node tools/trailer/voice_design.mjs create <out_dir>/<tag>.json <k> "<voice name>"
//        -> saves preview k as an account voice under that name (the voice tools look voices up by name)
// The key comes from ELEVENLABS_API_KEY (else the saved Windows value), never printed.
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const [mode, ...a] = process.argv.slice(2);
const post = async (url, body) => {
  const res = await fetch(url, { method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const j = await res.json();
  if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${JSON.stringify(j).slice(0, 400)}`);
  return j;
};
if (mode === 'previews') {
  const [dir, tag, description, text] = a;
  mkdirSync(dir, { recursive: true });
  const j = await post('https://api.elevenlabs.io/v1/text-to-voice/design', { voice_description: description, model_id: 'eleven_ttv_v3', text });
  const ids = [];
  j.previews.forEach((p, k) => {
    writeFileSync(path.join(dir, `${tag}_p${k + 1}.mp3`), Buffer.from(p.audio_base_64, 'base64'));
    ids.push(p.generated_voice_id);
  });
  writeFileSync(path.join(dir, `${tag}.json`), JSON.stringify({ description, text, ids }, null, 1));
  console.log(`${tag}: ${ids.length} previews`);
} else if (mode === 'create') {
  const [jf, k, name] = a;
  const d = JSON.parse(readFileSync(jf, 'utf8'));
  const v = await post('https://api.elevenlabs.io/v1/text-to-voice', { voice_name: name, voice_description: d.description, generated_voice_id: d.ids[Number(k) - 1] });
  console.log(`created ${name}: ${v.voice_id}`);
} else {
  console.log('usage: previews <dir> <tag> "<description>" "<text>" | create <tag.json> <k> "<name>"');
}

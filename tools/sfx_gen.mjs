// ElevenLabs sound effects (sound-generation), saved as MP3 layers in sound-inbox/sfx_gen/.
//   node tools/sfx_gen.mjs <name> <seconds> "<prompt>" [count]
// SFX_MODEL=<model id> in the env: that sound model (e.g. eleven_text_to_sound_v3).
// SFX_LOOP=1 in the env: a seamless loop (ElevenLabs' v2 sound model, its loop flag), for engine beds.
// -> sound-inbox/sfx_gen/<name>_<k>.mp3 (k = 1..count). Layer and level them with ffmpeg afterwards
// (tools/sfx_layer.sh: the prologue's paintball sounds).
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const [name, secs, prompt, countArg] = process.argv.slice(2);
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const out = path.join(ROOT, 'sound-inbox/sfx_gen');
mkdirSync(out, { recursive: true });
for (let k = 1; k <= Number(countArg ?? 1); k++) {
  const res = await fetch('https://api.elevenlabs.io/v1/sound-generation', {
    method: 'POST',
    headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ text: prompt, duration_seconds: Number(secs), prompt_influence: 0.6,
      ...(process.env.SFX_LOOP === '1' ? { loop: true, model_id: 'eleven_text_to_sound_v2' } : {}),
      ...(process.env.SFX_MODEL ? { model_id: process.env.SFX_MODEL } : {}) }),
  });
  if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
  const f = path.join(out, `${name}_${k}.mp3`);
  writeFileSync(f, Buffer.from(await res.arrayBuffer()));
  console.log(`wrote ${f}`);
}

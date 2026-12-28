// ElevenLabs Voice Design (eleven_ttv_v3): a voice from a description, auditioned, then saved to the account.
//   node tools/voice/design.mjs preview <outdir> "<description>" ["<sample text>"]
//       writes <outdir>/preview_<n>.mp3 for each preview and <outdir>/previews.json (their generated ids)
//   node tools/voice/design.mjs save <outdir> <n> "<voice name>" "<description>"
//       saves preview n as an account voice named <voice name> (then line.mjs can use it by name)
// The key: ELEVENLABS_API_KEY (env, else the user environment in the registry), never printed.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const [cmd, outdir, ...rest] = process.argv.slice(2);
const H = { 'xi-api-key': key, 'Content-Type': 'application/json' };

if (cmd === 'preview') {
  const [desc, text] = rest;
  const body = { voice_description: desc, model_id: 'eleven_ttv_v3' };
  if (text) body.text = text; else body.auto_generate_text = true;
  const r = await fetch('https://api.elevenlabs.io/v1/text-to-voice/design', { method: 'POST', headers: H, body: JSON.stringify(body) });
  if (!r.ok) throw new Error(`design ${r.status}: ${await r.text()}`);
  const j = await r.json();
  fs.mkdirSync(outdir, { recursive: true });
  const ids = [];
  (j.previews ?? []).forEach((p, i) => {
    fs.writeFileSync(path.join(outdir, `preview_${i}.mp3`), Buffer.from(p.audio_base_64, 'base64'));
    ids.push(p.generated_voice_id);
  });
  fs.writeFileSync(path.join(outdir, 'previews.json'), JSON.stringify({ description: desc, text: j.text ?? text, ids }, null, 1));
  console.log(`${ids.length} previews in ${outdir}`);
} else if (cmd === 'save') {
  const [n, name, desc] = rest;
  const ids = JSON.parse(fs.readFileSync(path.join(outdir, 'previews.json'), 'utf8')).ids;
  const r = await fetch('https://api.elevenlabs.io/v1/text-to-voice', { method: 'POST', headers: H,
    body: JSON.stringify({ voice_name: name, voice_description: desc, generated_voice_id: ids[Number(n)] }) });
  if (!r.ok) throw new Error(`save ${r.status}: ${await r.text()}`);
  const j = await r.json();
  console.log(`saved ${name}: ${j.voice_id}`);
} else {
  console.log('usage: design.mjs preview <outdir> "<description>" ["<text>"] | save <outdir> <n> "<name>" "<description>"');
}

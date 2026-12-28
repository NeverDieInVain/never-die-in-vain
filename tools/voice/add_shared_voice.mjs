// Adds a voice from the ElevenLabs shared voice library to the account, under a new name (the
// name the other voice tools look voices up by). Usage:
//   node tools/voice/add_shared_voice.mjs <public_owner_id> <voice_id> "<new name>"
// Find candidates with the shared-voices API (GET /v1/shared-voices?gender=female&language=ja ...).
// Story Mission 1's Hotaru Flight voices were added this way (see data/radio_lines.json speakers).

import { execFileSync } from 'node:child_process';

const [owner, voiceId, name] = process.argv.slice(2);
if (!owner || !voiceId || !name) {
  console.log('usage: add_shared_voice.mjs <public_owner_id> <voice_id> "<new name>"');
  process.exit(1);
}
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const have = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
const dup = have.find((v) => v.name.toLowerCase() === name.toLowerCase());
if (dup) {
  console.log(`already on the account: ${dup.name} (${dup.voice_id})`);
  process.exit(0);
}
const res = await fetch(`https://api.elevenlabs.io/v1/voices/add/${owner}/${voiceId}`, {
  method: 'POST',
  headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
  body: JSON.stringify({ new_name: name }),
});
const j = await res.json();
if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${JSON.stringify(j)}`);
console.log(`added ${name}: ${j.voice_id}`);

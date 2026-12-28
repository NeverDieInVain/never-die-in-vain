// Lists the ElevenLabs voices on the account: name | gender | accent | age | description.
import { execFileSync } from 'node:child_process';
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const out = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = out.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const res = await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } });
const json = await res.json();
for (const v of json.voices) console.log([v.name, v.labels?.gender, v.labels?.accent, v.labels?.age, v.labels?.description ?? v.labels?.descriptive ?? ''].join(' | '));

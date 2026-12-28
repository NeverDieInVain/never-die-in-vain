// Trailer v4: search the ElevenLabs shared voice library (candidates for the battle cry).
//   node tools/trailer/voice_search.mjs "<search>" [language] [gender]
// Prints public_owner_id | voice_id | name | accent | age | use case | descriptive | usage, then add one with
// tools/voice/add_shared_voice.mjs. The key comes from ELEVENLABS_API_KEY (else the saved Windows value), never printed.
import { execFileSync } from 'node:child_process';

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const [search = '', language = '', gender = 'female'] = process.argv.slice(2);
const q = new URLSearchParams({ page_size: '30', gender, ...(search ? { search } : {}), ...(language ? { language } : {}) });
const res = await fetch(`https://api.elevenlabs.io/v1/shared-voices?${q}`, { headers: { 'xi-api-key': key } });
const j = await res.json();
if (!res.ok) { console.log('ERROR', res.status, JSON.stringify(j).slice(0, 300)); process.exit(1); }
for (const v of j.voices ?? []) {
  console.log([v.public_owner_id, v.voice_id, v.name, v.accent, v.age, v.use_case, v.descriptive, v.usage_character_count_1y ?? v.cloned_by_count].join(' | ').slice(0, 220));
}

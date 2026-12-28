// Searches the ElevenLabs shared voice library (read-only): candidates for the generated-pilot pool.
//   node tools/voice/shared_search.mjs --gender female --language ja [--search "anime"] [--pages 3] [--sort trending|cloned_by_count]
// Prints: public_owner_id voice_id | name | gender age accent language | use case | descriptive | cloned | description
import { execFileSync } from 'node:child_process';

const argv = process.argv.slice(2);
const arg = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv[i + 1] : d;
};
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const seen = new Set();
for (let page = 0; page < Number(arg('--pages', 3)); page++) {
  const q = new URLSearchParams({ page_size: '100', page: String(page), language: arg('--language', 'ja') });
  for (const f of ['gender', 'search', 'sort', 'use_cases', 'age']) if (arg('--' + f)) q.set(f, arg('--' + f));
  const r = await fetch('https://api.elevenlabs.io/v1/shared-voices?' + q, { headers: { 'xi-api-key': key } });
  const j = await r.json();
  if (!r.ok) {
    console.error(r.status, JSON.stringify(j));
    break;
  }
  for (const v of j.voices ?? []) {
    if (seen.has(v.voice_id)) continue;
    seen.add(v.voice_id);
    console.log([`${v.public_owner_id} ${v.voice_id}`, v.name, `${v.gender} ${v.age} ${v.accent} ${v.language}`, v.use_case, v.descriptive, v.cloned_by_count, String(v.description ?? '').replace(/\s+/g, ' ').slice(0, 160)].join(' | '));
  }
  if (!j.has_more) break;
}

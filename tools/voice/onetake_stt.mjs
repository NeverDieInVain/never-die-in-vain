// Transcribes a one-take briefing with ElevenLabs speech-to-text (scribe_v1, word timestamps), a
// check independent of the TTS alignment that tools/voice/onetake_split.py cut by: no word may
// straddle a cut, and each piece's words should be its step's text.
//   node tools/voice/onetake_stt.mjs <sound-inbox/onetake/<mission>/takeN> ...
//   -> takeN.stt.json; then python tools/voice/onetake_check.py <takeN>

import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
for (const base of process.argv.slice(2)) {
  const form = new FormData();
  form.append('model_id', 'scribe_v1');
  form.append('language_code', 'jpn');
  form.append('timestamps_granularity', 'character');
  form.append('tag_audio_events', 'false');
  form.append('file', new Blob([readFileSync(`${base}.wav`)], { type: 'audio/wav' }), 'take.wav');
  const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': key }, body: form });
  if (!res.ok) throw new Error(`ElevenLabs STT ${res.status}: ${await res.text()}`);
  const j = await res.json();
  writeFileSync(`${base}.stt.json`, JSON.stringify(j, null, 1));
  console.log(`${base}: ${j.words?.length ?? 0} tokens`);
}

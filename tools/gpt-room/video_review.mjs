// Ask a video-capable model (Gemini via OpenRouter) to review a clip: the gait reviews (2026-10-14).
//   node tools/gpt-room/video_review.mjs <clip.mp4> "prompt" [model]   -> prints the reply
// The key comes from the environment (OPENROUTER_API_KEY, else the saved Windows value), never printed.
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';

function key() {
  let k = process.env.OPENROUTER_API_KEY;
  if (!k && process.platform === 'win32') {
    try {
      const out = execFileSync('reg', ['query', 'HKCU\\Environment', '/v', 'OPENROUTER_API_KEY'], { encoding: 'utf8' });
      k = out.match(/OPENROUTER_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!k) throw new Error('OPENROUTER_API_KEY is not set');
  return k;
}

const [clip, prompt, model = 'google/gemini-3.8-flash'] = process.argv.slice(2);
const b64 = fs.readFileSync(clip).toString('base64');
const body = {
  model,
  messages: [{ role: 'user', content: [
    { type: 'text', text: prompt },
    { type: 'video_url', video_url: { url: `data:video/mp4;base64,${b64}` } },
  ] }],
};
const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
  method: 'POST',
  headers: { Authorization: `Bearer ${key()}`, 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});
const j = await res.json();
if (!res.ok) { console.log('ERROR', res.status, JSON.stringify(j).slice(0, 600)); process.exit(1); }
console.log(j.choices?.[0]?.message?.content ?? JSON.stringify(j).slice(0, 600));

// Render one image from our own prompt straight to a file (no room post): the lobby build's prop sprites.
//   node tools/gpt-room/sprite.mjs <out.png> <size|-> <prompt file> [reference images...]
//   (IMAGE_MODEL=<OpenRouter id> overrides the model for this run, e.g. openai/gpt-image-2.5-sunburst)
// Uses the image model in agents.json (gpt-image) through OpenRouter, as art.mjs does; the key comes from the
// environment (OPENROUTER_API_KEY, or the saved Windows value) and is never printed.

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { AGENTS, IMAGE_TYPES } from './room.mjs';

const [out, size, promptFile, ...refs] = process.argv.slice(2);
if (!out || !promptFile) {
  console.log('usage: sprite.mjs <out.png> <size|-> <prompt file> [reference images...]');
  process.exit(1);
}

function apiKey() {
  let key = process.env.OPENROUTER_API_KEY;
  if (!key && process.platform === 'win32') {
    try {
      const o = execFileSync('reg', ['query', 'HKCU\\Environment', '/v', 'OPENROUTER_API_KEY'], { encoding: 'utf8' });
      key = o.match(/OPENROUTER_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!key) throw new Error('OPENROUTER_API_KEY is not set');
  return key;
}

const dataUrl = (p) => `data:${IMAGE_TYPES[path.extname(p).toLowerCase()] ?? 'image/png'};base64,${fs.readFileSync(p).toString('base64')}`;
const prompt = fs.readFileSync(promptFile, 'utf8').trim();
const body = { model: process.env.IMAGE_MODEL || AGENTS.image?.model || 'openai/gpt-image-2', prompt, output_format: 'png', quality: 'high' };
if (size && size !== '-') body.size = size;
if (refs.length) body.input_references = refs.map((r) => ({ type: 'image_url', image_url: { url: dataUrl(r) } }));
const res = await fetch('https://openrouter.ai/api/v1/images', {
  method: 'POST',
  headers: { Authorization: `Bearer ${apiKey()}`, 'Content-Type': 'application/json', 'X-Title': 'Game rooms' },
  body: JSON.stringify(body),
});
const json = await res.json().catch(() => ({}));
if (!res.ok) {
  console.error(`image request failed ${res.status}: ${json.error?.message ?? JSON.stringify(json).slice(0, 400)}`);
  process.exit(2);
}
const b64 = json.data?.[0]?.b64_json;
if (!b64) {
  console.error('no image returned');
  process.exit(3);
}
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, Buffer.from(b64, 'base64'));
console.log(path.resolve(out), json.usage?.cost !== undefined ? `($${json.usage.cost.toFixed(4)})` : '');

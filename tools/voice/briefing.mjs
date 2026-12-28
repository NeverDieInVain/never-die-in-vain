// (Tachibana's, Kurenai's and Kuze's briefings are now recorded as one-take sessions instead: tools/voice/onetake.mjs, docs/voices.md.)
// Records the briefing lines (data/briefing_lines.json) that have no audio yet, clean (no radio
// treatment), like line.mjs. A line's "speaker" picks the voice from radio_lines.json speakers
// (default: the captain's, KU). Usage: node tools/voice/briefing.mjs [--force] [id ...]
//   -> audio/briefing/<id>.wav

import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { sheet, sheetIdFor } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const FORCE = argv.includes('--force');
const ids = argv.filter((a) => !a.startsWith('--'));
const brief = JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8'));
const radio = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
for (const l of brief.lines) {
  if (ids.length && !ids.includes(l.id)) continue;
  const out = path.join(ROOT, 'audio/briefing', `${l.id}.wav`);
  if (!FORCE && existsSync(out)) continue;
  // the speaker's voice sheet (data/voice_sheets.json): its voice, settings and drift check (line.mjs)
  const sid = sheetIdFor(l.speaker ?? 'KU');
  const voice = sheet(sid)?.voice ?? radio.speakers[l.speaker ?? 'KU']?.voice;
  execFileSync('node', [path.join(ROOT, 'tools/voice/line.mjs'), out, voice, `${l.tags ?? ''} ${l.say ?? l.ja}`.trim()], { stdio: 'inherit', env: { ...process.env, VOICE_SHEET: sid } });
}

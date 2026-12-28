// Sound-effect QC (the gpt-room "sound" room, a fresh context per clip, as tools/voice/clip_qc.mjs): Gemini listens to
// one clip and scores it against what it's meant to be.
//   node tools/sfx_qc.mjs "<what it should sound like>" <file> [<file> ...]
// Prints "PASS|REJECT  N/10  file  why" per clip.
import { execFileSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';
import { ask, CONFIG, post } from './gpt-room/room.mjs';

const [want, ...files] = process.argv.slice(2);
for (const file of files) {
  const mp3 = path.join(os.tmpdir(), `sfxqc_${path.basename(file).replace(/[^\w]/g, '_')}.mp3`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', file, '-ac', '1', '-b:a', '128k', mp3]);
  const prompt = `Sound effect QC, a fresh listen please: ONE attached clip, for a war game's ambience. It should be: ${want}\n\n` +
    'Reply with exactly two lines first:\nVERDICT: PASS or REJECT\nSCORE: N/10 (does it sound like that, real and clean, usable in a game mix)\n' +
    'then one short line describing what you actually hear. REJECT: intelligible words or speech, music, a robotic / synthetic artefact, laughter, ' +
    'cartoonish or comic delivery, gore sounds, or nothing like the description.';
  let reply = '';
  for (let tries = 0; tries < 3 && !/VERDICT/i.test(reply); tries++) {
    try {
      CONFIG.maxMessages = 1;
      CONFIG.maxAudio = 1;
      post('sound', 'claude', prompt, { attachments: [mp3] });
      reply = (await ask('sound', 'gemini')).map((m) => m.text).join('\n');
    } catch (e) {
      reply = `(error ${e.message})`;
    }
  }
  const v = ((reply.match(/VERDICT\W*(PASS|REJECT)/i) ?? [])[1] ?? 'UNREAD').toUpperCase();
  const sc = (reply.match(/SCORE\W*(\d+)/i) ?? [])[1] ?? '?';
  const why = reply.split('\n').filter((l) => l.trim() && !/VERDICT|SCORE/i.test(l)).join(' ').slice(0, 220);
  console.log(`${v}  ${sc}/10  ${path.basename(file)}  ${why}`);
}

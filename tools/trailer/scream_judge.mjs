// Trailer v12 drop scream QC, step 3 (docs/trailer_plan_v12.md): Gemini listens to ONE take per message (a fresh
// context each, the gpt-room "sound" room, as tools/voice/clip_qc.mjs) and scores the acting. Its scores run
// generous, so the prompt is brutal and the pick is made on the ranking, the speech-to-text and the shape too.
//   node tools/trailer/scream_judge.mjs <dir> [take.wav ...]      (no takes: every .wav in <dir>)
// Prints "N/10  rawness R  power P  conviction C  <take>  why" per take, and writes <dir>/judge.json.
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';

const argv = process.argv.slice(2);
const JA = argv.includes('--ja');  // v12: the Japanese line, 全機、撃てぇぇーっ！ (zenki, uteee!) or 全機、射撃開始ーっ！ (zenki, shageki kaishi!)
const NOW = argv.includes('--now');  // 2026-11-02 audition: a young male lead screams 他に道はねぇんだ！ (there's no other way)
const [dir, ...only] = argv.filter((a) => a !== '--ja' && a !== '--now');
const takes = (only.length ? only : readdirSync(dir).filter((f) => f.endsWith('.wav'))).map((f) => path.basename(f));
const store = path.join(dir, NOW ? 'judge_now.json' : JA ? 'judge_ja.json' : 'judge.json');
const done = existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};
const PROMPT = 'Voice casting, a fresh listen please: ONE attached clip. A grim anime mecha war trailer (giant alien invasion, ' +
  'pilots fighting to the death). This is THE moment the music drops: a commander SCREAMS the order "ALL UNITS, OPEN FIRE!" ' +
  'into the radio as the whole line opens up. It must be a raw, throat-ripping battle cry at full exertion: the words already ' +
  'yelled (not spoken), the "FIIIRE" torn open and held, the voice cracking or tearing from the strain, total conviction, ' +
  'terrifying. A 10 is an actor shredding their voice for real. Anything polite, announcer-like, theatrical/hammy, cartoonish, ' +
  'whiny, breathy, held back, sing-song, comic, or "spoken then screamed" scores 3 or less. A wrong, missing or extra word, ' +
  'a laugh, a glitch or a robotic artefact scores 1. Be brutal: most takes should score 5 or less.\n\n' +
  'Reply with exactly these lines first:\nSCORE: N/10\nRAWNESS: N/10 (vocal tear, strain)\nPOWER: N/10 (volume, exertion)\n' +
  'CONVICTION: N/10 (believable, not hammy)\nWORDS: exactly "all units, open fire"? yes/no\nthen one short line why.';
const PROMPT_JA = PROMPT
  .replace('SCREAMS the order "ALL UNITS, OPEN FIRE!" into the radio', 'SCREAMS the order in Japanese, 全機、撃てぇぇぇーっ！ ("zenki, uteeee!": all units, fire!) or 全機、射撃開始ーっ！ ("zenki, shageki kaishi!": all units, open fire!), into the radio')
  .replace('the "FIIIRE" torn open and held', 'the last vowel torn open and held')
  .replace('WORDS: exactly "all units, open fire"? yes/no', 'WORDS: clearly "zenki" then "ute" (or "shageki kaishi"), natural Japanese, nothing else? yes/no (say what you hear)');
const PROMPT_NOW = 'Voice casting, a fresh listen please: ONE attached clip. A grim anime mecha war story (giant alien invasion, ' +
  'pilots fighting to the death). The young male lead, a hot-blooded teenage pilot, is pushed past breaking point and SCREAMS in ' +
  'Japanese 他に道はねぇんだ！ ("hoka ni michi wa nee nda!": there is no other way!) or これしかねぇんだ！ ("kore shika nee nda!": ' +
  'this is the only way!). Think the rawest shonen anime protagonist screams: throat-ripping, desperate, furious, the voice cracking ' +
  'or tearing from the strain, total conviction. It can be a punchy throaty yell or a long drawn-out battle cry, either is fine. ' +
  'A 10 is a top anime voice actor shredding his voice for real. Anything polite, announcer-like, hammy, cartoonish, whiny, breathy, ' +
  'held back, sing-song, comic, too old/deep for a teenager, or "spoken then screamed" scores 3 or less. A wrong, missing or extra ' +
  'word, a laugh, a glitch or a robotic artefact scores 1. Be brutal: most takes should score 5 or less.\n\n' +
  'Reply with exactly these lines first:\nSCORE: N/10\nRAWNESS: N/10 (vocal tear, strain)\nPOWER: N/10 (volume, exertion)\n' +
  'CONVICTION: N/10 (believable, not hammy)\nWORDS: clearly one of those lines, natural Japanese, nothing else? yes/no (say what you hear)\nthen one short line why.';
let next = 0;
await Promise.all(Array.from({ length: 1 }, async () => {
  while (next < takes.length) {
    const t = takes[next++];
    if (done[t]) continue;
    const mp3 = path.join(os.tmpdir(), `scream_${t.replace(/\.wav$/, '')}.mp3`);
    execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', path.join(dir, t), '-ac', '1', '-b:a', '160k', mp3]);
    let reply = '';
    for (let tries = 0; tries < 3 && !/SCORE/i.test(reply); tries++) {
      try {
        CONFIG.maxMessages = 1;
        CONFIG.maxAudio = 1;
        post('sound', 'claude', NOW ? PROMPT_NOW : JA ? PROMPT_JA : PROMPT, { attachments: [mp3] });
        reply = (await ask('sound', 'gemini')).map((m) => m.text).join('\n');
      } catch (e) {
        reply = `(error ${e.message})`;
      }
    }
    const num = (k) => Number((reply.match(new RegExp(`${k}\\W*(\\d+(?:\\.\\d+)?)\\s*/\\s*10`, 'i')) ?? [])[1] ?? NaN);
    const why = reply.split('\n').filter((x) => x.trim() && !/^(SCORE|RAWNESS|POWER|CONVICTION|WORDS)/i.test(x.trim()))[0] ?? '';
    const words = /WORDS\W*yes/i.test(reply);
    done[t] = { score: num('SCORE'), raw: num('RAWNESS'), power: num('POWER'), conv: num('CONVICTION'), words, why: why.trim().slice(0, 220) };
    writeFileSync(store, JSON.stringify(done, null, 1));
    const d = done[t];
    console.log(`${String(d.score).padStart(4)}/10  raw ${d.raw}  power ${d.power}  conv ${d.conv}  ${words ? 'words' : 'WORDS?'}  ${t}  ${d.why}`);
  }
}));

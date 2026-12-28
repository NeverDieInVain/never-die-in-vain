// Trailer v12 drop scream QC, step 1 (docs/trailer_plan_v12.md): ElevenLabs speech-to-text (scribe_v1, English,
// word timestamps) on every take, so a take that doesn't say "all units, open fire" (garbled, a word missing or
// added) is out before anyone judges the acting.
//   node tools/trailer/scream_stt.mjs <dir> [take.wav ...] [--ja]     (no takes: every .wav in <dir>; --ja: the Japanese line)
// Writes <take>.stt.json beside each take and prints "OK|WORDS  <take>  <transcript>". The key comes from
// ELEVENLABS_API_KEY (else the saved Windows value), never printed.
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const argv = process.argv.slice(2);
const JA = argv.includes('--ja');  // v12: the Japanese line (全機、撃てぇーっ！ / 全機、射撃開始ーっ！), STT in Japanese
const NOW = argv.includes('--now');  // 2026-11-02 audition: 他に道はねぇんだ！ / これしかねぇんだ！ (there's no other way)
const [dir, ...only] = argv.filter((a) => a !== '--ja' && a !== '--now');
const JA_OK = /^(全機|ぜんき|前期|全期|ゼンキ)(撃て|うて|打て|討て|ウテ|射撃開始|しゃげきかいし|射撃かいし)$/;
const NOW_OK = /^(他に|ほかに|外に|ホカニ)(道|みち|ミチ)[はわ]?(ね|ねえ|ない|無い|ナイ)(んだ|んだよ|のだ)?(よ|お|ぉ|う)*$|^(これしか|コレシカ)(ね|ねえ|ない|無い)(んだ)?(よ)?$/;
const jaNorm = (s) => s.replace(/[\s、。，．,.!！?？~〜ー―‐\-…・「」]/g, '').replace(/[ぇェえエぁァっッ]+$/, '').replace(/[ぇェぁァっッ]/g, '');
const takes = (only.length ? only : readdirSync(dir).filter((f) => f.endsWith('.wav'))).map((f) => path.join(dir, path.basename(f)));
const WANT = ['all', 'units', 'open', 'fire'];
const norm = (s) => s.toLowerCase().replace(/[^a-z ]/g, ' ').replace(/(.)\1{2,}/g, '$1$1').split(/\s+/).filter(Boolean)
  .map((w) => w.replace(/^fi+r+e*$/, 'fire').replace(/^fi+e*r+$/, 'fire').replace(/^o+pen$/, 'open'));
let next = 0;
await Promise.all(Array.from({ length: 4 }, async () => {
  while (next < takes.length) {
    const f = takes[next++];
    const out = f.replace(/\.wav$/, '.stt.json');
    let j;
    if (existsSync(out)) j = JSON.parse(readFileSync(out, 'utf8'));
    else {
      const form = new FormData();
      form.append('model_id', 'scribe_v1');
      form.append('language_code', JA || NOW ? 'jpn' : 'eng');
      form.append('timestamps_granularity', 'word');
      form.append('tag_audio_events', 'true');
      form.append('file', new Blob([readFileSync(f)], { type: 'audio/wav' }), 'take.wav');
      const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': key }, body: form });
      if (!res.ok) { console.log(`ERROR ${path.basename(f)} STT ${res.status}`); continue; }
      j = await res.json();
      writeFileSync(out, JSON.stringify(j, null, 1));
    }
    const words = norm((j.words ?? []).filter((w) => w.type === 'word').map((w) => w.text).join(' '));
    const wt = (j.words ?? []).filter((w) => w.type === 'word').map((w) => w.text);
    const ok = NOW ? wt.some((_, k) => NOW_OK.test(jaNorm(wt.slice(k).join('')).replace(/[よおぉうー]+$/, '')))
      : JA ? wt.some((_, k) => JA_OK.test(jaNorm(wt.slice(k).join(''))))
      : words.length === WANT.length && WANT.every((w, i) => words[i] === w);
    console.log(`${ok ? 'OK   ' : 'WORDS'}  ${path.basename(f)}  ${JSON.stringify(j.text)}`);
  }
}));

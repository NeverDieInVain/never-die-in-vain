// One clip per message, a fresh context each (gpt-room "sound" room, CONFIG.maxMessages 1): Gemini
// listens to a single voice clip and scores it against its line (words, pronunciation, clean
// start and end, delivery for the tags). For the lines a change re-recorded: radio bodies
// (audio/radio/body/<id>.wav, the name-free part of a call), free-form radio takes
// (audio/radio/<id>.wav) and briefing pieces ("brief:<id>": audio/briefing/<id>.wav, or
// "brief:<id>@<dir>" for a split one-take piece not installed yet).
//   node tools/voice/clip_qc.mjs [--context "what's going on"] id brief:id brief:id@dir net:id ...
// Prints "PASS|REJECT  N/10  id  why" per clip and "REJECT a,b" at the end.

import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { driftFlag } from './voice_sheet.mjs';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const DATA = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
for (const f of readdirSync(path.join(ROOT, 'data')).filter((f) => /^radio_lines_.*\.json$/.test(f)).map((f) => 'data/' + f)) {  // (every line file, as lines.mjs reads them)
  if (existsSync(path.join(ROOT, f))) Object.assign(DATA.lines, JSON.parse(readFileSync(path.join(ROOT, f), 'utf8')).lines);
}
const BRIEF = Object.fromEntries(JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8')).lines.map((l) => [l.id, l]));
const argv = process.argv.slice(2);
const ci = argv.indexOf('--context');
const CONTEXT = ci >= 0 ? argv.splice(ci, 2)[1] : 'A hard, grim Japanese war game (giant alien invasion, mech pilots). Combat radio is high-stress and urgent; quiet lines are quiet on purpose.';
const rejects = [];
for (const spec of argv) {
  let file;
  let brief;
  if (spec.startsWith('pa:')) {
    // A base PA announcement (audio/lounge/pa/<id>.wav, data/pa_lines.json): over the tannoy, horn-speaker filtered on purpose.
    const id = spec.slice(3);
    const l = JSON.parse(readFileSync(path.join(ROOT, 'data/pa_lines.json'), 'utf8')).lines.find((x) => x.id === id);
    file = path.join(ROOT, 'audio/lounge/pa', `${id}.wav`);
    const who = (DATA.speakers[l.speaker ?? 'KU']?.about ?? '').split(':')[0].slice(0, 200);
    brief = `${who}, making an announcement over a military base's PA tannoy (a click on and off, a horn speaker and a room: filtered on purpose). It should say exactly (Japanese): "${l.say ?? l.ja}" (meaning: "${l.en}"). Tone asked for: ${l.tags}; a routine announcement, crisp and clear, not panicked`;
  } else if (spec.startsWith('intro:')) {
    // A new-intro talk's take (audio/intro/<vo>.ogg, data/intro/i2_*.json): in the room, clean, no radio. Your own replies: <vo> = i2_me_NN_<voice>.
    const vo = spec.slice(6);
    const base = vo.replace(/_(bright|cool|hero|deep)$/, '');
    let hit = null;
    const look = (ls) => { for (const l of ls ?? []) { if (l.vo === base) hit = l; for (const o of l.choice ?? []) { if (o.vo === base) hit = { ...o, who: 'the player character' }; look(o.then); } } };
    for (const f of readdirSync(path.join(ROOT, 'data/intro'))) if (f.startsWith('i2_')) look(JSON.parse(readFileSync(path.join(ROOT, 'data/intro', f), 'utf8')).lines);
    file = path.join(ROOT, 'audio/intro', `${vo}.ogg`);
    brief = `${hit.who}, a young military cadet or officer, speaking in person in a room (clean, no radio). It should say exactly (Japanese): "${hit.say ?? hit.ja}" (meaning: "${hit.en}").`;
  } else if (spec.startsWith('net:')) {
    // An army-net take (audio/army_net/<id>.wav): far off on a crowded field net, under the radio.
    file = path.join(ROOT, 'audio/army_net', `${spec.slice(4)}.wav`);
    brief = 'a soldier in a trench being overrun, heard far off on a crowded, distorted army field-radio net (narrow band, static, a squelch at each end, on purpose): a man screaming as he is killed. No words are needed; it should read as a real, horrifying death scream on the net, not comic, not a monster, not an animal.';
  } else if (spec.startsWith('brief:')) {
    const [id, dir] = spec.slice(6).split('@');
    const b = BRIEF[id];
    file = dir ? path.join(dir, `${id}.wav`) : path.join(ROOT, 'audio/briefing', `${id}.wav`);
    const who = (DATA.speakers[b.speaker ?? 'KU']?.about ?? '').split(':')[0].slice(0, 200);
    brief = `${who}, briefing her pilots in person in a briefing room (clean, no radio filter). It should say exactly (Japanese): "${b.say ?? b.ja}" (meaning: "${b.en}"). Tone asked for: ${b.tags}`;
  } else if (!DATA.lines[spec] && DATA.lines[spec.replace(/_(?:tsf_)?[a-z0-9]+$/, '')]?.speaker === 'ME') {
    // A player-voice take of an ME line: <id>_<voice> (bright, cool, hero, deep; a persona's, e.g. h4).
    const id = spec.replace(/_(?:tsf_)?[a-z0-9]+$/, '');
    const l = DATA.lines[id];
    const vk = spec.slice(id.length + 1);
    const pv = DATA.callsigns.voices?.[`ME_${vk}`] ?? DATA.callsigns.persona_voices?.[vk] ?? vk;
    const meBody = path.join(ROOT, 'audio/radio/body', `${spec}.wav`);
    const isMeBody = l.to && existsSync(meBody);  // (a call's body in that voice: the RADIO WHEEL's calls)
    file = isMeBody ? meBody : path.join(ROOT, 'audio/radio', `${spec}.wav`);
    brief = `the player's own pilot (voice "${pv}"), over a radio (radio-filtered on purpose). ${isMeBody ? 'This clip is only the BODY of a call: the game puts the callsign ("Taka-One, this is Taka-Four,") in front of it, so it starts mid-call with no name. ' : ''}It should say exactly (Japanese): "${l.say ?? l.ja}" (meaning: "${l.en}"). Tone asked for: ${l.tags}`;
  } else {
    // (<id>@<dir>: an audition take somewhere else, e.g. lines.mjs --voice ... --outdir <dir>)
    const [lid, adir] = spec.split('@');
    const l = DATA.lines[lid];
    const body = path.join(ROOT, 'audio/radio/body', `${lid}.wav`);
    const isBody = !adir && l.to && existsSync(body);
    file = adir ? path.join(adir, `${lid}.wav`) : isBody ? body : path.join(ROOT, 'audio/radio', `${spec}.wav`);
    const who = (DATA.speakers[l.speaker]?.about ?? l.speaker).split(':')[0].slice(0, 200);
    brief = `${who}, over a radio (radio-filtered on purpose). ${isBody ? 'This clip is only the BODY of a call: the game puts the callsign ("Zero-Four,") in front of it, so it starts mid-call with no name. ' : ''}It should say exactly (Japanese): "${l.say ?? l.ja}" (meaning: "${l.en}"). Tone asked for: ${l.tags}`;
  }
  if (!existsSync(file)) {
    console.log(`NOFILE ${spec}`);
    rejects.push(spec);
    continue;
  }
  const mp3 = path.join(os.tmpdir(), `clipqc_${spec.replace(/[^\w]/g, '_')}.mp3`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', file, '-ac', '1', '-b:a', '128k', mp3]);
  const prompt = `Voice QC, a fresh listen please: ONE attached clip. ${CONTEXT}\nThe speaker: ${brief}\n\n` +
    'Reply with exactly two lines first:\nVERDICT: PASS or REJECT\nSCORE: N/10 (overall: the right words, natural Japanese pronunciation, clean first and last sounds, and a delivery that suits the line and its tone)\n' +
    'then one short line why. REJECT a wrong, missing or extra word, a mispronounced word, a clipped first or last sound, a glitch or artefact, a long dead lead-in, a delivery clearly at odds with the tone, or STILTED, CHOPPY phrasing: the sentence read one or two words at a time with a pause or a reset of intonation after each little chunk ("I talk, like this, very stilted") instead of flowing the way a person really speaks.';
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
  const s = (reply.match(/SCORE\W*(\d+(?:\.\d+)?)\s*\/\s*10/i) ?? [])[1] ?? '?';
  const why = reply.split('\n').filter((x) => x.trim() && !/^(VERDICT|SCORE)/i.test(x.trim()))[0] ?? '';
  console.log(`${v.padEnd(6)} ${String(s).padStart(4)}/10  ${spec}  ${why.trim().slice(0, 180)}`);
  // voice drift (tools/voice/voice_sheet.mjs): flagged by the fingerprint check when it was recorded
  const d = driftFlag(file);
  if (d) console.log(`DRIFT  ${spec}  vs ${d.sheet}/${d.tier}: ${d.why.join('; ')}`);
  if (v !== 'PASS' || d) rejects.push(spec);
}
console.log(`REJECT ${rejects.length ? rejects.join(',') : '-'}`);

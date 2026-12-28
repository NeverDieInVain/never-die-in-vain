// THE VOLK DATA's radio (the Developer 2026-11-06: the classroom's footage, "in russian they discuss what they are seeing"): the Soviet
// pilots' lines (script passed by GPT for natural spoken Russian), eleven_v3 through the radio chain, into audio/volk/<id>.wav.
//   node tools/voice/volk_lines.mjs [ids,comma,separated] [seed]
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { normalise, pcm16ToFloat, trim, vox, writeWav } from '../gpt-room/audiofx.mjs';

const VOICES = { V1: 'aJC9di73GYKqRpVCR663', V2: 'lS2dOWEY3p813guFg8oB', V3: 'gRp20jh5cr1dR3Lhhapi', V4: 'g1G73EpCIdK4HUyDiLYF' };
const QUIET = '[tense] [hushed] [uneasy]';
const SHOUT = '[shouting] [urgent] [frightened]';
const LINES = [
  ['w1', 'V2', QUIET, 'Товарищ капитан, стены... Это не скала. Тут плиты, их будто уложили.'],
  ['w2', 'V1', '[tense] [firm] [low voice]', 'Вижу. Регистраторы не выключать. Пишите каждый метр.'],
  ['w3', 'V3', QUIET, 'Тихо-то как... Куда они все делись?'],
  ['w4', 'V4', '[nervous] [young] [tense]', 'Осветительная догорает. Сбрасываю ещё одну.'],
  ['c1', 'V2', SHOUT, 'Контакт! Танковый класс, прямо по курсу! Их там полно!'],
  ['c2', 'V1', '[shouting] [urgent] [commanding]', 'Огонь по готовности! Боеприпасы берегите!'],
  ['c3', 'V4', '[panicked] [shouting]', 'Они всё лезут из темноты!'],
  ['a1', 'V3', '[frightened] [rising panic]', 'В стене что-то... Оно движется. Стена...'],
  ['a1s', 'V3', '[screaming in terror] [screaming]', 'А-а-а-а-а!'],
  ['a2', 'V2', '[shouting] [desperate]', 'Третий! Волк-три, ответь! Третий!'],
  ['a3', 'V1', '[strained] [flat] [holding it together]', 'Всё, его нет. Не стойте. Двигайтесь.'],
  ['g1', 'V4', '[awed] [frightened] [whispering]', 'Стены светятся... Зелёным. Видите?'],
  ['g2', 'V2', '[hushed] [shaken]', 'Что это за место...'],
  ['e1', 'V1', '[exhausted] [quiet] [bitter pride]', 'Стоять. Всё. Дальше не пройти. Ну что, товарищи, поздравляю. Сюда ещё ни один человек не забирался.'],
  ['e2', 'V2', '[bitter] [exhausted]', 'Поздравляю... Ха.'],
  ['e3', 'V1', '[firm] [urgent]', 'Волк-четыре, у тебя топлива больше всех. Забирай запись с регистратора и возвращайся на поверхность. Это приказ.'],
  ['e4', 'V4', '[desperate] [voice cracking] [shouting]', 'Товарищ капитан, я вас здесь не брошу!'],
  ['e5', 'V1', '[shouting] [urgent] [angry]', 'Без этой записи всё было зря. Уходи! Сейчас же!'],
  ['r1', 'V2', SHOUT, 'Боковой тоннель! Они лезут из тоннеля! Их сотни!'],
  ['r2', 'V1', '[shouting] [urgent] [desperate]', 'Держать их! Дайте мальчишке уйти!'],
  ['r3', 'V2', '[screaming in agony] [terrified]', 'Они на мне! Снимите их! Снимите!'],
  ['r3s', 'V2', '[screaming in agony] [death scream]', 'А-а-а-а-а!'],
  ['r4', 'V1', '[strained] [dying] [gentle]', 'Волк-четыре... Выберись, сынок.'],
  ['r4s', 'V1', '[death cry] [choking] [strangled shout]', 'А-а-а-а...'],
  ['r5', 'V4', '[breathing hard] [crying] [whispering to himself]', 'Выберусь. Я выберусь... Выберусь.'],
];

const only = process.argv[2] && process.argv[2] !== 'all' ? process.argv[2].split(',') : null;
const seed = Number(process.argv[3] ?? 1);
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
mkdirSync('audio/volk', { recursive: true });
for (const [id, who, tags, text] of LINES) {
  if (only && !only.includes(id)) continue;
  const body = { text: `${tags} ${text}`, model_id: 'eleven_v3', seed: seed * 1000 + id.charCodeAt(0) + id.charCodeAt(1), voice_settings: { stability: 0.0, similarity_boost: 0.75 } };
  const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${VOICES[who]}?output_format=pcm_24000`, {
    method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`ElevenLabs ${id} ${res.status}: ${await res.text()}`);
  const dry = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
  const x = normalise(vox(dry, { wear: 0.85, hiss: 0.75, seed: 7 + id.charCodeAt(1) }), 0.92);
  writeFileSync(`audio/volk/${id}.wav`, writeWav(x));
  console.log(id, who, (x.length / 24000).toFixed(2) + ' s');
}

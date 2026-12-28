// The docs/VOICE_PROMPTING.md way of prompting a line on eleven_v4, shared by every recording tool (suite.mjs,
// ab_lines.mjs, lines.mjs and callsigns.mjs for a v4 sheet): the line's real Japanese (not the old kana "say"),
// a single ！, no scream-only segment (rule 9: "AAAA isnt real voice lines"), and ONE voice-only tag picked from
// the old tag stack. Never [urgent] (it made an alarm beep on v4), laughs or sighs (stray noises).
//
// RESTRAINT (the Developer 2026-11-19: "you need to be MUCH more conservative with which lines get urgent, because
// now the v4 REALLY acts it"; the old v3 tag stacks were pushed loud to stop v3 sounding bored): a LOUD tag
// ([screaming] [shouting] [panicked] ...) only on a LOUD line, someone dying or a friend just lost. Every other
// line gets [tense] instead, and its inner ！ become 。 (one ！ at most, at the end).

export const V4_MODEL = 'eleven_v4';

const PICK = [
  [/screaming at the top|blood-curdling|screaming in (agony|anguish)|shrieking|screaming/, '[screaming]'],
  [/yelling/, '[yelling]'], [/shouting|roaring/, '[shouting]'],
  [/terrified|hysterical/, '[terrified]'], [/panicked|frantic/, '[panicked]'],
  [/furious|enraged|vicious|fierce|aggressive/, '[furious]'], [/angry|exasperated/, '[angry]'],
  [/desperate|pleading|strained|pained/, '[desperate]'], [/sobbing|crying|devastated|anguished|voice breaking|voice cracking/, '[crying]'],
  [/whisper/, '[whispering]'], [/exhausted|tired/, '[exhausted]'], [/nervous|uneasy|scared|shaky/, '[nervous]'],
  [/relieved/, '[relieved]'], [/wry|sarcastic|joking|teasing|smirking/, '[wry]'], [/grim|cold|flat/, '[grim]'],
  [/quiet|soft|gentle|calm/, '[calm]'], [/tense|focused|determined|firm/, '[tense]'],
];
const LOUD_TAGS = new Set(['[screaming]', '[yelling]', '[shouting]', '[terrified]', '[panicked]', '[furious]', '[angry]', '[desperate]']);

/** Pool line categories (data/pilot_pool.json "<cat>.<x>") that may be LOUD: dying, being eaten, a mate just lost. */
export const LOUD_CATS = new Set(['bite_scream', 'breach_plea', 'breached', 'eaten', 'panic', 'lasered', 'downed', 'c_downed',
  'n_react_down', 'wingdown', 'grief', 'c_grief', 'n_grief', 'n_react_dead', 'c_latched', 'eject',
  'sd', 'bail', 'n_react_sd']);  // (self-destruct / bail-out / a mate self-destructing: dying moments, the Developer 2026-11-19)

/** Is a radio line (data/radio_lines*.json) LOUD: screamed, or about dying / a death / being breached. */
export function loudLine(id, l) {
  if (l?.v4_loud !== undefined) return !!l.v4_loud;
  if (l?.intensity === 'scream') return true;
  if (/scream|shriek/i.test(String(l?.tags ?? '')) && /breach|grief|eaten|bite|downed|dead|dying|death|lasered|eject|kia|lost/i.test(id)) return true;
  if (/^an_/.test(id)) return true;  // (the army net: the line being overrun, recast 2026-11-19 and kept as approved)
  return /breach|grief|eaten|_bite|downed|_dead|dying|death|lasered|_kia|panic|eject|bail|jam|onme|latched|react_down|fourdown|^fury_/i.test(id);
}

/** The one tag ('' = none) for an old tag stack; not LOUD -> a loud pick becomes [tense]. (A line's own "v4_tag" wins: callers.) */
export function v4Tag(tags, loud = true) {
  const t = String(tags ?? '').toLowerCase();
  for (const [re, tag] of PICK) if (re.test(t)) return !loud && LOUD_TAGS.has(tag) ? '[tense]' : tag;
  return '';
}

/** A segment that is only a scream / noise (ぎゃああ, うわあああッ, ごぼっ): 3+ such sounds. ああ "yeah" stays. */
const wordless = (g) => {
  const s = g.replace(/[—―…！!？?、。\s]/g, '');
  return /^[うぎきひいわあぁぃやゃごぼがッっー〜~]+$/.test(s) && [...s].length >= 3;
};

/** The line's Japanese for v4: scream-only segments dropped, a single ！, no dash / ellipsis tail. '' = no words at all.
 *  Not LOUD: inner ！ become 。, and a shouted ッ before a ！ goes. */
export function v4Ja(ja, loud = true) {
  const segs = String(ja ?? '').split(/(?<=[、。！？!?…—―])/);
  const kept = segs.filter((g) => !wordless(g)).join('');
  let s = kept.replace(/！！+/g, '！').replace(/[—―…]+$/, '！').replace(/^[、。！]+/, '').trim();
  if (!loud) s = s.replace(/ ?!/g, '！').replace(/ッ！/g, '！').replace(/！\s*(?=.)/g, '。').replace(/。+/g, '。');
  return s;
}

/** "[tag] 日本語" ('' if the line has no words: don't record it). */
export function v4Text(tags, ja, loud = true) {
  const body = v4Ja(ja, loud);
  if (!body) return '';
  const tag = v4Tag(tags, loud);
  return tag ? `${tag} ${body}` : body;
}

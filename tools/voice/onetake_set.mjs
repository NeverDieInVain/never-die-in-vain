// Which briefing lines a one-take session reads, in order (shared by onetake.mjs and onetake_qc.mjs):
//   <mission>                  its "briefing" steps' lines (or an older mission's "slides" lines)
//   <name>=<id>,<id>,...       a list of data/briefing_lines.json ids; an item ending in * takes every
//                              id with that prefix, in the file's order (e.g. kuze_sj=sj_b_open*,sj_b_sat)
// -> { name, lines: [briefing line objects] }

import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');

export function resolveSet(spec) {
  const brief = JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8'));
  const byId = Object.fromEntries(brief.lines.map((l) => [l.id, l]));
  let name = spec;
  let ids = [];
  if (spec.includes('=')) {
    name = spec.slice(0, spec.indexOf('='));
    for (const item of spec.slice(spec.indexOf('=') + 1).split(',')) {
      if (item.endsWith('*')) ids.push(...brief.lines.map((l) => l.id).filter((id) => id.startsWith(item.slice(0, -1))));
      else ids.push(item);
    }
  } else {
    const m = JSON.parse(readFileSync(path.join(ROOT, 'data/missions', `${spec}.json`), 'utf8'));
    if (m.briefing) ids = m.briefing.filter((s) => s.line).map((s) => s.line);
    else ids = (m.slides ?? []).flatMap((s) => s.lines ?? []);
  }
  ids = [...new Set(ids)];
  // (a radio line's id, not a briefing's: a session of radio barks read as one take, e.g. Kurenai's second-element
  // orders st_cw_ku_el_*; split with onetake_split.py --out <dir>, then each piece through tools/voice/radioize.mjs)
  for (const id of ids) {
    if (byId[id]) continue;
    const r = radioLine(id);
    if (!r) throw new Error(`no briefing or radio line ${id}`);
    byId[id] = r;
  }
  return { name, lines: ids.map((id) => byId[id]) };
}

let RADIO = null;
function radioLine(id) {
  if (!RADIO) {
    RADIO = {};
    for (const f of ['radio_lines.json', 'radio_lines_sortie.json', 'radio_lines_refugee.json', 'radio_lines_seawall.json', 'radio_lines_landing.json', 'radio_lines_captain.json', 'radio_lines_snd.json', 'radio_lines_otherwing.json', 'radio_lines_armynet.json']) {
      try {
        Object.assign(RADIO, JSON.parse(readFileSync(path.join(ROOT, 'data', f), 'utf8')).lines);
      } catch (e) {
        // (a file not there)
      }
    }
  }
  const l = RADIO[id];
  return l ? { id, ...l } : null;
}

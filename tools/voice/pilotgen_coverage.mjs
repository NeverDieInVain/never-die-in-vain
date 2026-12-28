// Coverage of the generated pilots' banks (audio/pilots/<voice>.json): for every ACTIVE voice, every bark
// category a generated pilot can need, for every personality the voice plays (a category's own variant for
// that personality or its common one), the three callsign forms for all callsigns, the slot callsigns
// and the banter bodies. Prints a markdown table (category x voice) and the gaps.
//   node tools/voice/pilotgen_coverage.mjs [--all]
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const ALL = process.argv.includes('--all');
const voices = POOL.voices.filter((v) => ALL || v.active !== false);
const bank = (k) => {
  const f = path.join(ROOT, 'audio/pilots', `${k}.json`);
  return existsSync(f) ? JSON.parse(readFileSync(f, 'utf8')).clips : {};
};
const cats = [...new Set(Object.keys(POOL.lines).filter((l) => !l.startsWith('bt_') && !POOL.lines[l].voice).map((l) => l.split('.')[0]))];
const rows = [];
const gaps = [];
const B = Object.fromEntries(voices.map((v) => [v.key, bank(v.key)]));
for (const c of cats) {
  const row = [c];
  for (const v of voices) {
    const vars = Object.keys(POOL.lines).filter((l) => l.split('.')[0] === c && (!POOL.lines[l].gender || POOL.lines[l].gender === v.gender));
    // every personality this voice plays must find a take: its own variant or a common one
    const miss = v.fits.filter((p) => !vars.some((l) => B[v.key][`line_${l}`] && (!POOL.lines[l].pers || POOL.lines[l].pers.includes(p))));
    // (a "group" category, the breach plea: one take of the group is the voice's)
    const ok = POOL.lines[vars[0]]?.group ? vars.some((l) => B[v.key][`line_${l}`]) : miss.length === 0;
    row.push(ok ? 'Y' : 'MISSING');
    if (!ok) gaps.push(`${v.key}:${c}${miss.length ? ' (' + miss.join('/') + ')' : ''}`);
  }
  rows.push(row);
}
const count = (v, pre) => Object.keys(B[v.key]).filter((k) => k.startsWith(pre)).length;
const N = POOL.callsigns.length;
const bt = Object.keys(POOL.lines).filter((l) => l.startsWith('bt_'));
for (const [label, fn, want] of [
  ['names (urgent) /' + N, (v) => count(v, 'name_'), N],
  ['namec (calm) /' + N, (v) => count(v, 'namec_'), N],
  ['names_ (screamed) /' + N, (v) => count(v, 'names_'), N],
  ['slot callsigns', (v) => count(v, 'to_') + count(v, 'from_'), null],
  ['banter bodies /' + bt.length, (v) => bt.filter((l) => B[v.key][`line_${l}`]).length, bt.length],
]) {
  const row = [label];
  for (const v of voices) {
    const n = fn(v);
    row.push(String(n));
    if (want && n < want) gaps.push(`${v.key}:${label.split(' ')[0]} ${n}/${want}`);
  }
  rows.push(row);
}
console.log(`| category | ${voices.map((v) => v.key).join(' | ')} |`);
console.log(`|---|${voices.map(() => '---').join('|')}|`);
for (const r of rows) console.log(`| ${r.join(' | ')} |`);
const cells = cats.length * voices.length;
const okCells = rows.slice(0, cats.length).reduce((s, r) => s + r.slice(1).filter((x) => x === 'Y').length, 0);
console.log(`\nCOVERAGE categories ${okCells}/${cells} (${((100 * okCells) / cells).toFixed(1)}%), ${voices.length} voices, ${cats.length} categories`);
console.log(`GAPS ${gaps.length ? gaps.join(', ') : '-'}`);

// Tripo (tripo3d.ai) 3D generation, beside meshy.mjs: one image or front / left / back / right views to a GLB.
// The key lives in the user's environment (TRIPO_API_KEY), never in the repo, logs or builds.
//
// API v3 (developers.tripo3d.ai/en/docs, read 2026-12-15): base https://openapi.tripo3d.ai/v3, Bearer key,
// every answer {code: 0, data}. POST /files (multipart "file") -> data.file_token;
// POST /generation/image-to-model {input: token, model, ...} or
// POST /generation/multiview-to-model {inputs: [{front: token}, {left: ..}, {back: ..}, {right: ..}], model, ...}
// -> data.task_id; GET /tasks/{id} until status "success" -> data.output.model_url (+ rendered_image_url).
// face_limit caps the triangles (the docs advise 20,000 or more on v3; smart_low_poly: 500-20,000).
// About 20-30 credits ($0.20-0.30) a model. Outputs are kept 7 days: download at once.
//
// Like Meshy's, the result is raw: it lands in models-inbox/ and goes through cleanup before the game.
//
// CLI: node tools/gpt-room/tripo.mjs balance
//      node tools/gpt-room/tripo.mjs <name> <outDir> --front a.png [--left b.png --back c.png --right d.png]
//                                    [--faces 30000] [--no-pbr] [--detailed] [--low-poly]

import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

const API = 'https://openapi.tripo3d.ai/v3';
const MODEL = 'v3.1-20260211';

function tripoKey() {
  let key = process.env.TRIPO_API_KEY;
  if (!key && process.platform === 'win32') {
    try {
      const out = execFileSync('reg', ['query', 'HKCU\\Environment', '/v', 'TRIPO_API_KEY'], { encoding: 'utf8' });
      key = out.match(/TRIPO_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!key) throw new Error('TRIPO_API_KEY is not set');
  return key;
}

async function call(method, endpoint, body) {
  const headers = { Authorization: `Bearer ${tripoKey()}` };
  let payload;
  if (body instanceof FormData) payload = body;
  else if (body) {
    headers['Content-Type'] = 'application/json';
    payload = JSON.stringify(body);
  }
  const res = await fetch(`${API}/${endpoint}`, { method, headers, body: payload });
  const txt = await res.text();
  let json = null;
  try { json = JSON.parse(txt); } catch {}
  if (!res.ok || !json || json.code !== 0) throw new Error(`Tripo ${endpoint} ${res.status}: ${txt.slice(0, 400)}`);
  return json.data;
}

export async function balance() {
  return call('GET', 'account/balance');
}

async function upload(file) {
  const ext = path.extname(file).slice(1).toLowerCase();
  const form = new FormData();
  form.append('file', new Blob([fs.readFileSync(file)], { type: `image/${ext === 'jpg' ? 'jpeg' : ext}` }), path.basename(file));
  const d = await call('POST', 'files', form);
  return d.file_token;
}

async function waitFor(id, { timeoutS = 1800, onProgress } = {}) {
  const t0 = Date.now();
  let last = -1;
  for (;;) {
    const t = await call('GET', `tasks/${id}`);
    if (t.status === 'success') return t;
    if (['failed', 'cancelled', 'banned', 'expired'].includes(t.status)) {
      throw new Error(`Tripo task ${id} ${t.status}: ${t.error_code ?? ''} ${t.error_message ?? ''}`);
    }
    if (onProgress && t.progress !== last) {
      last = t.progress;
      onProgress(t.progress ?? 0);
    }
    if ((Date.now() - t0) / 1000 > timeoutS) throw new Error(`Tripo task ${id} timed out (${t.status} ${t.progress}%)`);
    await new Promise((r) => setTimeout(r, 5000));
  }
}

async function download(url, file) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`download ${res.status}`);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.from(await res.arrayBuffer()));
  return file;
}

/**
 * Make a model. views: {front, left?, back?, right?} absolute paths; front alone = image to 3D,
 * two or more = multi-view. faces: the triangle cap (face_limit). extra: any other body fields.
 * Returns {glb, thumb, task, credits}. Files land in outDir as <name>.glb / <name>.png.
 */
export async function makeModel(name, { views, outDir, faces = 30000, pbr = true, detailed = false, lowPoly = false, extra = {}, onProgress } = {}) {
  if (!views?.front) throw new Error('tripo: a front view is required');
  const body = { model: MODEL, texture: true, pbr, face_limit: faces, ...extra };
  if (detailed) body.texture_quality = 'detailed';
  if (lowPoly) body.smart_low_poly = true;
  const keys = ['front', 'left', 'back', 'right'].filter((k) => views[k]);
  let endpoint;
  if (keys.length === 1) {
    endpoint = 'generation/image-to-model';
    body.input = await upload(views.front);
  } else {
    endpoint = 'generation/multiview-to-model';
    body.inputs = [];
    for (const k of keys) body.inputs.push({ [k]: await upload(views[k]) });
  }
  const { task_id: id } = await call('POST', endpoint, body);
  const task = await waitFor(id, { onProgress });
  const ext = path.extname(new URL(task.output.model_url).pathname) || '.glb';
  const glb = await download(task.output.model_url, path.join(outDir, `${name}${ext}`));
  let thumb = null;
  if (task.output.rendered_image_url) thumb = await download(task.output.rendered_image_url, path.join(outDir, `${name}.png`));
  return { glb, thumb, task: id, credits: task.credits_consumed };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const a = process.argv.slice(2);
  if (a[0] === 'balance') {
    const b = await balance();
    console.log(`balance ${b.balance} credits (${b.balance_amount} ${b.currency}), frozen ${b.frozen}`);
  } else {
    const [name, outDir] = a;
    const opt = (k) => (a.includes(k) ? a[a.indexOf(k) + 1] : undefined);
    const views = {};
    for (const k of ['front', 'left', 'back', 'right']) if (opt(`--${k}`)) views[k] = path.resolve(opt(`--${k}`));
    const r = await makeModel(name, {
      views, outDir: path.resolve(outDir), faces: Number(opt('--faces') ?? 30000), pbr: !a.includes('--no-pbr'),
      detailed: a.includes('--detailed'), lowPoly: a.includes('--low-poly'),
      onProgress: (p) => console.log(`tripo ${name} ${p}%`),
    });
    console.log(JSON.stringify(r));
  }
}

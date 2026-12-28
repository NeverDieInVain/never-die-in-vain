// Meshy (meshy.ai) 3D generation for the rooms: an image or a text prompt to a textured GLB.
// The key lives in the user's environment (MESHY_API_KEY), never in the repo, logs or builds:
// read like the OpenRouter key (process env, else the saved Windows value).
//
// Image to 3D: POST /openapi/v1/image-to-3d {image_url (a data URI is fine), ...} -> task id;
// GET /openapi/v1/image-to-3d/{id} until SUCCEEDED -> model_urls.glb, thumbnail_url.
// Text to 3D: POST /openapi/v2/text-to-3d {mode: "preview", prompt} -> id; then
// {mode: "refine", preview_task_id} for the textured model; GET /openapi/v2/text-to-3d/{id}.
//
// Everything Meshy makes is raw: dense and messy. It lands in models-inbox/ (ignored by Godot and
// git) and goes through the Blender cleanup (tools/blender) before anything reaches the game.

import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const API = 'https://api.meshy.ai/openapi';

function meshyKey() {
  let key = process.env.MESHY_API_KEY;
  if (!key && process.platform === 'win32') {
    try {
      const out = execFileSync('reg', ['query', 'HKCU\\Environment', '/v', 'MESHY_API_KEY'], { encoding: 'utf8' });
      key = out.match(/MESHY_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!key) throw new Error('MESHY_API_KEY is not set');
  return key;
}

async function call(method, endpoint, body) {
  const res = await fetch(`${API}/${endpoint}`, {
    method,
    headers: { Authorization: `Bearer ${meshyKey()}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const txt = await res.text();
  if (!res.ok) throw new Error(`Meshy ${endpoint} ${res.status}: ${txt.slice(0, 400)}`);
  return txt ? JSON.parse(txt) : {};
}

async function waitFor(kind, id, { timeoutS = 1200, onProgress } = {}) {
  const t0 = Date.now();
  let last = -1;
  for (;;) {
    const t = await call('GET', `${kind}/${id}`);
    if (t.status === 'SUCCEEDED') return t;
    if (t.status === 'FAILED' || t.status === 'CANCELED' || t.status === 'EXPIRED') {
      throw new Error(`Meshy task ${id} ${t.status}: ${t.task_error?.message ?? ''}`);
    }
    if (onProgress && t.progress !== last) {
      last = t.progress;
      onProgress(t.progress ?? 0);
    }
    if ((Date.now() - t0) / 1000 > timeoutS) throw new Error(`Meshy task ${id} timed out (${t.status} ${t.progress}%)`);
    await new Promise((r) => setTimeout(r, 6000));
  }
}

async function download(url, file) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`download ${res.status}`);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.from(await res.arrayBuffer()));
  return file;
}

function dataUri(file) {
  const ext = path.extname(file).slice(1).toLowerCase();
  const mime = ext === 'jpg' ? 'jpeg' : ext;
  return `data:image/${mime};base64,${fs.readFileSync(file).toString('base64')}`;
}

/**
 * Make a model. image: an absolute path (image to 3D) or prompt: text (text to 3D).
 * opts: polycount (target triangles, Meshy's remesh), topology 'triangle' | 'quad', pbr, artStyle.
 * Returns {glb, thumb, task, triangles?}. Files land in outDir as <name>.glb / <name>.png.
 */
export async function makeModel(name, { image, prompt, outDir, polycount = 30000, topology = 'triangle', pbr = false, artStyle = 'realistic', onProgress } = {}) {
  let task;
  let kind;
  if (image) {
    kind = 'v1/image-to-3d';
    const { result } = await call('POST', kind, {
      image_url: dataUri(image),
      enable_pbr: pbr,
      should_remesh: true,
      topology,
      target_polycount: polycount,
      should_texture: true,
    });
    task = await waitFor(kind, result, { onProgress });
  } else {
    kind = 'v2/text-to-3d';
    // The standing rule (the Developer, 2026-10-13): every human gets normal flat feet, never heels
    // (Meshy gave the female pilot heels). Text prompts for a person say so; for image to 3D, crop or
    // pick a source image that shows flat boots. tools/blender/meshy_pilot.py replaces any heels left.
    if (/\b(pilot|person|human|man|woman|girl|boy|soldier|character|figure)\b/i.test(prompt) && !/heel/i.test(prompt)) {
      prompt = `${prompt}, flat-soled boots, no heels`;
    }
    // The standing rule (the Developer, 2026-10-25): no headsets, visor bands, ear pieces or head-mounted gear.
    if (/\b(pilot|person|human|man|woman|girl|boy|soldier|character|figure|head)\b/i.test(prompt) && !/no headset/i.test(prompt)) {
      prompt = `${prompt}, no headset, no visor band, no ear pieces, no head-mounted gear`;
      if (prompt.length > 600) console.warn('meshy: prompt over 600 chars with the no-headset rule; shorten the brief');
    }
    const { result: pid } = await call('POST', kind, {
      mode: 'preview', prompt, art_style: artStyle, should_remesh: true, topology, target_polycount: polycount,
    });
    await waitFor(kind, pid, { onProgress: (p) => onProgress?.(p / 2) });
    const { result: rid } = await call('POST', kind, { mode: 'refine', preview_task_id: pid, enable_pbr: pbr });
    task = await waitFor(kind, rid, { onProgress: (p) => onProgress?.(50 + p / 2) });
  }
  const glb = await download(task.model_urls.glb, path.join(outDir, `${name}.glb`));
  let thumb = null;
  if (task.thumbnail_url) thumb = await download(task.thumbnail_url, path.join(outDir, `${name}.png`));
  return { glb, thumb, task: task.id };
}

/**
 * Multi-image to 3D (docs.meshy.ai/en/api/multi-image-to-3d): POST /openapi/v1/multi-image-to-3d
 * {image_urls: 1-4 views (data URIs are fine; for meshy-7.1 / latest the FIRST is the front), ai_model,
 * should_remesh, topology, target_polycount, texture_prompt?, pose_mode?} -> id; GET .../{id}.
 * images: absolute paths, front first. extra: any other body fields (e.g. {geometry_resolution: '2k'}).
 * Returns {glb, thumb, task, credits}. Files land in outDir as <name>.glb / <name>.png.
 */
export async function makeModelMulti(name, { images, outDir, polycount = 30000, topology = 'triangle', remesh = true, pbr = false, aiModel = 'latest', texturePrompt, extra = {}, onProgress } = {}) {
  const kind = 'v1/multi-image-to-3d';
  const body = {
    image_urls: images.map(dataUri),
    ai_model: aiModel,
    enable_pbr: pbr,
    should_remesh: remesh,
    topology,
    target_polycount: polycount,
    should_texture: true,
    ...extra,
  };
  if (texturePrompt) body.texture_prompt = texturePrompt;
  const { result } = await call('POST', kind, body);
  const task = await waitFor(kind, result, { onProgress });
  const glb = await download(task.model_urls.glb, path.join(outDir, `${name}.glb`));
  let thumb = null;
  if (task.thumbnail_url) thumb = await download(task.thumbnail_url, path.join(outDir, `${name}.png`));
  return { glb, thumb, task: task.id, credits: task.consumed_credits };
}

/**
 * Remesh (docs.meshy.ai/en/api/remesh): POST /openapi/v1/remesh {input_task_id | model_url, topology, target_polycount,
 * target_formats} -> id; GET .../{id} -> model_urls.glb. Re-reduces a FINISHED model to a new triangle budget and
 * rebakes its textures onto the new mesh (5 credits). Use this, never Blender's Decimate, on a textured Meshy model:
 * Decimate keeps the old normal map, which no longer lines up and crumples the surface (Meshy's blog, 2026-10-22).
 * Give taskId (any SUCCEEDED Meshy generation) or glb (a local .glb, sent as a data URI).
 */
export async function remesh(name, { taskId, glb, polycount = 10000, topology = 'triangle', outDir, onProgress } = {}) {
  const kind = 'v1/remesh';
  const body = { topology, target_polycount: polycount, target_formats: ['glb'] };
  if (taskId) body.input_task_id = taskId;
  else body.model_url = `data:application/octet-stream;base64,${fs.readFileSync(glb).toString('base64')}`;  // (remesh wants this MIME)
  const { result } = await call('POST', kind, body);
  const task = await waitFor(kind, result, { onProgress });
  const out = await download(task.model_urls.glb, path.join(outDir, `${name}.glb`));
  return { glb: out, task: task.id, credits: task.consumed_credits };
}

/**
 * Resize (docs.meshy.ai/en/api/resize): POST /openapi/v1/resize {input_task_id | model_url, resize_height (m) |
 * resize_longest_side (m), origin_at: 'bottom' | 'center'} -> id; GET .../{id} -> model_urls.glb. Uniform scale only
 * (no single-axis stretch), 1 credit. Remesh's own resize_height / origin_at are deprecated in favour of this.
 * Give taskId (any SUCCEEDED Meshy task, e.g. a remesh) or glb (a local .glb).
 */
export async function resize(name, { taskId, glb, height, longestSide, originAt = 'bottom', outDir, onProgress } = {}) {
  const kind = 'v1/resize';
  const body = { origin_at: originAt };
  if (height) body.resize_height = height;
  else body.resize_longest_side = longestSide;
  if (taskId) body.input_task_id = taskId;
  else body.model_url = `data:application/octet-stream;base64,${fs.readFileSync(glb).toString('base64')}`;
  const { result } = await call('POST', kind, body);
  const task = await waitFor(kind, result, { onProgress });
  const out = await download(task.model_urls.glb, path.join(outDir, `${name}.glb`));
  return { glb: out, task: task.id, credits: task.consumed_credits };
}

/**
 * Multi-view sheet (docs.meshy.ai/en/api/image-to-image): POST /openapi/v1/image-to-image {ai_model, prompt,
 * reference_image_urls: [one image], generate_multi_view: true} -> id; GET .../{id} -> image_urls (front, side, back).
 * ai_model: nano-banana(-2|-2-lite|-pro), gpt-image-2, gpt-image-2-5-flare | -sunburst. Up to 3 views (fewer if it can't
 * separate them). One concept image becomes the three views for makeModelMulti, consistent with each other (no GPT turnaround drift).
 * Downloads <name>_0.png, _1.png, ... and returns {images, task, credits}.
 */
export async function multiView(name, { image, prompt = 'the same character, front, side and back views', aiModel = 'gpt-image-2-5-sunburst', outDir, onProgress } = {}) {
  const kind = 'v1/image-to-image';
  const { result } = await call('POST', kind, {
    ai_model: aiModel, prompt, reference_image_urls: [dataUri(image)], generate_multi_view: true,
  });
  const task = await waitFor(kind, result, { onProgress });
  const images = [];
  for (const [i, url] of (task.image_urls ?? []).entries()) {
    images.push(await download(url, path.join(outDir, `${name}_${i}.png`)));
  }
  return { images, task: task.id, credits: task.consumed_credits };
}

// ---- Rigging and animation (docs.meshy.ai/en/api/rigging, /animation, /animation-library) ----
// POST /openapi/v1/rigging {input_task_id | model_url (a public URL or a data URI of a .glb, <= 100 MB,
// the character facing +Z), height_meters (default 1.7), texture_image_url?} -> id;
// GET /openapi/v1/rigging/{id} -> result.rigged_character_glb_url / _fbx_url, plus
// result.basic_animations.{walking,running}_{glb,fbx,armature_glb}_url. Humanoid, textured only.
// POST /openapi/v1/animations {rig_task_id, action_id | action_ids (1-10, merged into one file),
// post_process?: {operation_type: 'change_fps', fps: 24|25|30|60}} -> id;
// GET /openapi/v1/animations/{id} -> result.animation_glb_url / animation_fbx_url.
// GET /openapi/v1/animations/library (free) lists the action ids (0 Idle, 1 Walking_Woman, 30 Casual_Walk,
// 14 Run_02, 32/33 Chair_Sit_Idle_F/M, 438 Ladder_Climb_Loop, ...).

function glbDataUri(file) {
  return `data:model/gltf-binary;base64,${fs.readFileSync(file).toString('base64')}`;
}

/**
 * Rig a humanoid. Give taskId (a Meshy image/text-to-3D task) or glb (a local .glb path, sent as a
 * data URI) or modelUrl. Downloads <name>_rigged.glb (+ .fbx) and the basic walking / running GLBs
 * when present (<name>_walking.glb, <name>_running.glb, + _armature variants).
 * Returns {task, files, result, credits}.
 */
export async function rig(name, { taskId, glb, modelUrl, heightMeters = 1.7, textureImage, outDir, onProgress } = {}) {
  const body = { height_meters: heightMeters };
  if (taskId) body.input_task_id = taskId;
  else body.model_url = modelUrl ?? glbDataUri(glb);
  if (textureImage) body.texture_image_url = dataUri(textureImage);
  const { result: id } = await call('POST', 'v1/rigging', body);
  const task = await waitFor('v1/rigging', id, { onProgress });
  const r = task.result ?? {};
  const files = {};
  const get = async (url, suffix) => {
    if (url) files[suffix] = await download(url, path.join(outDir, `${name}_${suffix}`));
  };
  await get(r.rigged_character_glb_url, 'rigged.glb');
  await get(r.rigged_character_fbx_url, 'rigged.fbx');
  const b = r.basic_animations ?? {};
  await get(b.walking_glb_url, 'walking.glb');
  await get(b.walking_armature_glb_url, 'walking_armature.glb');
  await get(b.running_glb_url, 'running.glb');
  await get(b.running_armature_glb_url, 'running_armature.glb');
  return { task: id, files, result: r, credits: task.consumed_credits };
}

/**
 * Animate a rigged character: rigTaskId from rig(); actionId (one) or actionIds (up to 10, merged
 * into one GLB). fps: optional change_fps post-process (24/25/30/60). Downloads <name>.glb.
 * Returns {task, glb, result, credits}.
 */
export async function animate(name, { rigTaskId, actionId, actionIds, fps, outDir, onProgress } = {}) {
  const body = { rig_task_id: rigTaskId };
  if (actionIds) body.action_ids = actionIds;
  else body.action_id = actionId;
  if (fps) body.post_process = { operation_type: 'change_fps', fps };
  const { result: id } = await call('POST', 'v1/animations', body);
  const task = await waitFor('v1/animations', id, { onProgress });
  const r = task.result ?? {};
  const glb = r.animation_glb_url ? await download(r.animation_glb_url, path.join(outDir, `${name}.glb`)) : null;
  return { task: id, glb, result: r, credits: task.consumed_credits };
}

/** The animation library (free): the list of {action_id, name, category, ...}. */
export async function animationLibrary() {
  const r = await call('GET', 'v1/animations/library');
  return r.result ?? r;
}

/**
 * Auto Split (docs.meshy.ai/en/api/auto-split): POST /openapi/v1/print/split {input_task_id (a SUCCEEDED Meshy 6/7
 * generation), mode: auto | by_parts | by_color, prompt (by_parts / by_color: names 1-10 parts), layout: assembled}
 * -> id; GET .../{id} -> model_urls.glb, part_count. 10 credits. The parts come back UNTEXTURED (a flat vertex colour
 * each) but assembled in place: a cutting guide for the textured model (tools/blender/pilot_split_head.py).
 */
export async function split(name, { taskId, mode = 'by_parts', prompt, outDir, onProgress } = {}) {
  const kind = 'v1/print/split';
  const body = { input_task_id: taskId, mode, layout: 'assembled', target_formats: ['glb'] };
  if (prompt) body.prompt = prompt;
  const { result } = await call('POST', kind, body);
  const task = await waitFor(kind, result, { onProgress });
  const glb = await download(task.model_urls.glb, path.join(outDir, `${name}.glb`));
  return { glb, task: task.id, parts: task.part_count, credits: task.consumed_credits };
}

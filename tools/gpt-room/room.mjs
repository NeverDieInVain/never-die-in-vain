// The rooms: persistent chatlogs shared by Claude Code, the Developer and
// other models (via OpenRouter). Each room has its own log, brief and
// members, and a model sees only the rooms it's in: ask one model something
// in its private room and the others never see it.
//
// Agents (agents.json) come in kinds:
//   chat   reads its room's log and replies (GPT, Gemini, ...)
//   image  renders the request as an image (the image model)
//   music  renders the request as an audio clip (Lyria)
//   voice  performs the request as spoken lines (gpt-audio)
//   sfx    renders a sound effect (ElevenLabs)
//   tts    voices lines with a chosen ElevenLabs voice
// A chat agent can hand work to a generator in its room by writing
// <request to="lyria">prompt</request> in its reply.
//
// Models have no memory between calls, so every reply is built from the
// room's brief (brief.md, which the Developer edits) and its chatlog.

import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { paScene, pcm16ToFloat, space, trim, vox, writeWav } from './audiofx.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const ROOT = path.resolve(HERE, '../..');
const ROOMS_FILE = path.join(ROOT, 'docs/rooms/rooms.json');
const ART_INBOX = path.join(ROOT, 'art-inbox');
const SOUND_INBOX = path.join(ROOT, 'sound-inbox');
const PROMPT_PACK = path.join(ROOT, 'docs/art/PROMPTS.md');
const SETUP = JSON.parse(fs.readFileSync(path.join(HERE, 'agents.json'), 'utf8'));

/** Every model that can be in a room, by id. */
export const AGENTS = Object.fromEntries(Object.entries(SETUP.agents).map(([id, a]) => [id, { id, ...a }]));
const GENERATORS = new Set(['image', 'music', 'voice', 'pa', 'sfx', 'tts']);

export const CONFIG = {
  // How much history a chat model sees on each reply.
  maxMessages: 60,
  // Older images, files and audio are replaced by a text note, to keep requests small.
  maxImages: 6,
  maxFiles: 4,
  maxAudio: 3,
  maxFileChars: 60000,
};

const API = 'https://openrouter.ai/api/v1';

// The key lives in the user's environment. A process started before the
// key was saved won't have it, so fall back to the saved Windows value.
function apiKey() {
  let key = process.env.OPENROUTER_API_KEY;
  if (!key && process.platform === 'win32') {
    try {
      const out = execFileSync('reg', ['query', 'HKCU\\Environment', '/v', 'OPENROUTER_API_KEY'], { encoding: 'utf8' });
      key = out.match(/OPENROUTER_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!key) throw new Error('OPENROUTER_API_KEY is not set');
  return key;
}

async function request(endpoint, body) {
  const res = await fetch(`${API}/${endpoint}`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${apiKey()}`, 'Content-Type': 'application/json', 'X-Title': 'Game rooms' },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const json = await res.json().catch(() => ({}));
    throw new Error(`OpenRouter ${endpoint} ${res.status}: ${json.error?.message ?? JSON.stringify(json)}`);
  }
  return res;
}

async function call(endpoint, body) {
  return (await request(endpoint, body)).json();
}

/** A streamed chat completion: the text, any audio (joined chunks) and the usage. */
async function stream(body) {
  const res = await request('chat/completions', { ...body, stream: true, usage: { include: true } });
  let text = '';
  const audio = [];
  let usage;
  let rest = '';
  for await (const chunk of res.body) {
    rest += Buffer.from(chunk).toString('utf8');
    const lines = rest.split('\n');
    rest = lines.pop();
    for (const line of lines) {
      if (!line.startsWith('data: ') || line === 'data: [DONE]') continue;
      const j = JSON.parse(line.slice(6));
      if (j.error) throw new Error(`OpenRouter: ${j.error.message ?? JSON.stringify(j.error)}`);
      const d = j.choices?.[0]?.delta;
      if (d?.content) text += d.content;
      if (d?.audio?.transcript) text += d.audio.transcript;
      if (d?.audio?.data) audio.push(Buffer.from(d.audio.data, 'base64'));
      if (j.usage) usage = j.usage;
    }
  }
  return { text: text.trim(), audio: Buffer.concat(audio), cost: usage?.cost };
}

// ---- rooms ----

/** Every room by id: the ones agents.json starts with, and any made since. */
export function rooms() {
  const made = fs.existsSync(ROOMS_FILE) ? JSON.parse(fs.readFileSync(ROOMS_FILE, 'utf8')) : {};
  return { ...SETUP.rooms, ...made };
}

export function room(id = 'main') {
  const r = rooms()[id];
  if (!r) throw new Error(`no room "${id}" (rooms: ${Object.keys(rooms()).join(', ')})`);
  return { id, ...r, abs: path.join(ROOT, r.dir) };
}

/** A new room with these members (agent ids); its brief starts as a copy of the main room's. */
export function createRoom(name, members) {
  const bad = members.filter((m) => !AGENTS[m]);
  if (bad.length) throw new Error(`unknown agents: ${bad.join(', ')}`);
  if (!members.length) throw new Error('a room needs at least one model in it');
  let id = slug(name);
  for (let n = 2; rooms()[id]; n++) id = `${slug(name)}-${n}`;
  const made = fs.existsSync(ROOMS_FILE) ? JSON.parse(fs.readFileSync(ROOMS_FILE, 'utf8')) : {};
  made[id] = { name: name.trim(), dir: `docs/rooms/${id}`, members };
  fs.mkdirSync(path.dirname(ROOMS_FILE), { recursive: true });
  fs.writeFileSync(ROOMS_FILE, JSON.stringify(made, null, 2) + '\n');
  const r = room(id);
  fs.mkdirSync(r.abs, { recursive: true });
  const main = room('main');
  if (fs.existsSync(path.join(main.abs, 'brief.md'))) fs.copyFileSync(path.join(main.abs, 'brief.md'), path.join(r.abs, 'brief.md'));
  return r;
}

const logFile = (r) => path.join(r.abs, 'chatlog.jsonl');
export const briefFile = (roomId) => path.join(room(roomId).abs, 'brief.md');

export function readLog(roomId = 'main') {
  const file = logFile(room(roomId));
  if (!fs.existsSync(file)) return [];
  return fs.readFileSync(file, 'utf8').split('\n').filter(Boolean).map((line) => JSON.parse(line));
}

function brief(r) {
  for (const file of [path.join(r.abs, 'brief.md'), path.join(room('main').abs, 'brief.md')]) {
    if (fs.existsSync(file)) return fs.readFileSync(file, 'utf8');
  }
  return '';
}

// ---- attachments ----

export const IMAGE_TYPES = { '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.webp': 'image/webp', '.gif': 'image/gif' };
export const AUDIO_TYPES = { '.mp3': 'audio/mpeg', '.wav': 'audio/wav', '.ogg': 'audio/ogg', '.flac': 'audio/flac', '.m4a': 'audio/mp4' };
const TEXT_TYPES = new Set(['.md', '.txt', '.json', '.jsonl', '.ts', '.tsx', '.js', '.mjs', '.cjs', '.html', '.css', '.csv', '.log', '.diff', '.patch', '.yml', '.yaml', '.xml', '.svg']);
const DOC_TYPES = { '.pdf': 'application/pdf' };
const MAX_ATTACHMENT = 20 * 1024 * 1024;

const ext = (p) => path.extname(p).toLowerCase();
export const isImage = (p) => ext(p) in IMAGE_TYPES;
export const isAudio = (p) => ext(p) in AUDIO_TYPES;
export const isAttachable = (p) => isImage(p) || isAudio(p) || ext(p) in DOC_TYPES || TEXT_TYPES.has(ext(p));

/** Saves uploaded bytes into a room's attachments folder; returns the repo-relative path. */
export function saveAttachment(roomId, name, bytes) {
  const r = room(roomId);
  const base = path.basename(name).replace(/[^\w.-]+/g, '_') || 'file';
  if (!isAttachable(base)) throw new Error(`unsupported file type: ${base}`);
  if (bytes.length > MAX_ATTACHMENT) throw new Error(`file too large: ${base}`);
  const dir = path.join(r.abs, 'attachments');
  fs.mkdirSync(dir, { recursive: true });
  const file = `${stamp()}-${base}`;
  fs.writeFileSync(path.join(dir, file), bytes);
  return `${r.dir}/attachments/${file}`;
}

/**
 * Accepts a repo-relative or absolute path. Files inside the repo are
 * referenced where they are; anything else (e.g. a screenshot elsewhere on
 * disk) is copied into the room's attachments.
 */
export function attach(roomId, p) {
  const abs = path.isAbsolute(p) ? path.normalize(p) : path.join(ROOT, p);
  if (!fs.existsSync(abs) || !fs.statSync(abs).isFile()) throw new Error(`file not found: ${p}`);
  if (!isAttachable(abs)) throw new Error(`unsupported file type: ${p}`);
  // A room with an outside member gets its own copy (the online API serves only the room's folder).
  const outside = room(roomId).members.some((m) => AGENTS[m]?.kind === 'external');
  const inRoom = abs.startsWith(room(roomId).abs + path.sep);
  if (abs.startsWith(ROOT + path.sep) && !abs.includes(`${path.sep}node_modules${path.sep}`) && (!outside || inRoom)) {
    return path.relative(ROOT, abs).split(path.sep).join('/');
  }
  return saveAttachment(roomId, path.basename(abs), fs.readFileSync(abs));
}

/** from: 'claude' | 'user' | an agent id. attachments: repo-relative or absolute paths (images, audio, documents). */
export function post(roomId, from, text, { attachments = [], kind = 'chat', cost } = {}) {
  const r = room(roomId);
  const paths = attachments.map((p) => attach(roomId, p));
  const msg = {
    id: randomUUID().slice(0, 8),
    ts: new Date().toISOString(),
    from,
    kind,
    text,
    images: paths.filter(isImage),
    audio: paths.filter(isAudio),
    files: paths.filter((p) => !isImage(p) && !isAudio(p)),
  };
  if (cost !== undefined) msg.cost = cost;
  fs.mkdirSync(r.abs, { recursive: true });
  fs.appendFileSync(logFile(r), JSON.stringify(msg) + '\n');
  return msg;
}

// How far Claude Code has read each room, as a message count. Kept out of git.
const seenFile = (roomId) => path.join(room(roomId).abs, '.claude-seen');

export function unseen(roomId = 'main') {
  const file = seenFile(roomId);
  const seen = fs.existsSync(file) ? Number(fs.readFileSync(file, 'utf8')) || 0 : 0;
  return readLog(roomId).slice(seen);
}

export function markSeen(roomId = 'main') {
  if (!fs.existsSync(logFile(room(roomId)))) return;
  fs.writeFileSync(seenFile(roomId), String(readLog(roomId).length));
}

// ---- a chat model's view of its room ----

export const speaker = (from) => (from === 'claude' ? 'Claude' : from === 'user' ? 'Developer' : AGENTS[from]?.name ?? from);

function dataUrl(rel) {
  const file = path.join(ROOT, rel);
  const mime = IMAGE_TYPES[ext(file)] ?? DOC_TYPES[ext(file)] ?? AUDIO_TYPES[ext(file)] ?? 'application/octet-stream';
  return `data:${mime};base64,${fs.readFileSync(file).toString('base64')}`;
}

/** A shared file as message content: text inline, PDFs as file parts. */
function fileParts(rel) {
  const file = path.join(ROOT, rel);
  if (!fs.existsSync(file)) return [{ type: 'text', text: `(file ${rel} no longer exists)` }];
  if (ext(file) in DOC_TYPES) return [{ type: 'file', file: { filename: path.basename(file), file_data: dataUrl(rel) } }];
  let body = fs.readFileSync(file, 'utf8');
  if (body.length > CONFIG.maxFileChars) body = body.slice(0, CONFIG.maxFileChars) + '\n[... truncated]';
  return [{ type: 'text', text: `=== file: ${rel} ===\n${body}\n=== end of ${rel} ===` }];
}

function audioPart(rel) {
  const file = path.join(ROOT, rel);
  if (!fs.existsSync(file)) return { type: 'text', text: `(audio ${rel} no longer exists)` };
  return { type: 'input_audio', input_audio: { data: fs.readFileSync(file).toString('base64'), format: ext(file).slice(1) } };
}

function systemPrompt(r, agent, extra) {
  const others = r.members.filter((m) => m !== agent.id).map((m) => AGENTS[m]);
  const helpers = others.filter((a) => GENERATORS.has(a.kind));
  const pack = agent.promptPack && fs.existsSync(PROMPT_PACK) ? fs.readFileSync(PROMPT_PACK, 'utf8') : '';
  return [
    `You are ${agent.name}, a member of a persistent chatroom ("${r.name}") with Claude (an AI coding agent building`,
    `the game) and the Developer (the human who owns the game)${others.length ? `, and ${others.map((a) => a.name).join(', ')}` : ''}.`,
    'Messages from others are prefixed with their name in brackets, e.g. [Developer]. You see the recent chatlog every',
    'time you reply; earlier history may be trimmed.',
    agent.role ? `Your role: ${agent.role}.` : '',
    'The Developer has the final say on all decisions.',
    helpers.length
      ? [
          '',
          '# Models you can ask for work',
          ...helpers.map((a) => `- ${a.name} (id "${a.id}"): ${a.about ?? a.kind}.`),
          'To have one make something, put the exact prompt in your reply as <request to="id">prompt</request>.',
          'It sees only that prompt, nothing else from this room, so make it complete. Its result is posted to the room.',
        ].join('\n')
      : '',
    '',
    '# Brief from the Developer',
    brief(r),
    pack ? `\n# Art prompt pack used by the project (docs/art/PROMPTS.md)\n${pack}` : '',
    extra ? `\n# For this reply\n${extra}` : '',
  ].join('\n');
}

function chatMessages(r, agent) {
  const log = readLog(r.id).slice(-CONFIG.maxMessages);
  // Only the most recent images, files and audio are sent in full; older ones become a note naming the path.
  const recent = (key, budget) => {
    const keep = new Set();
    for (let i = log.length - 1; i >= 0 && budget > 0; i--) {
      if (log[i][key]?.length) {
        keep.add(i);
        budget -= log[i][key].length;
      }
    }
    return keep;
  };
  const withImages = recent('images', CONFIG.maxImages);
  const withFiles = recent('files', CONFIG.maxFiles);
  const withAudio = agent.hears ? recent('audio', CONFIG.maxAudio) : new Set();

  return log
    .map((m, i) => {
      const mine = m.from === agent.id;
      const role = mine ? 'assistant' : 'user';
      const label = mine ? '' : `[${speaker(m.from)}] `;
      const shared = [...(m.images ?? []), ...(m.audio ?? []), ...(m.files ?? [])];
      const note = shared.length ? `\n(attached: ${shared.join(', ')})` : '';
      const extras = [];
      // (an attachment deleted since, e.g. old test shots, is skipped rather than breaking the room)
      if (withImages.has(i)) for (const img of m.images) if (fs.existsSync(path.join(ROOT, img))) extras.push({ type: 'image_url', image_url: { url: dataUrl(img) } });
      if (withAudio.has(i)) for (const a of m.audio) if (fs.existsSync(path.join(ROOT, a))) extras.push(audioPart(a));
      if (withFiles.has(i)) for (const file of m.files) extras.push(...fileParts(file));
      if (!extras.length) return { role, content: `${label}${m.text}${note}` };
      // Assistant messages can't carry attachments, so what a model posted is shown back to it as a user-side message.
      if (role === 'assistant') {
        return [
          { role, content: m.text || '(attachment)' },
          { role: 'user', content: [{ type: 'text', text: `[room] Attachments you posted: ${shared.join(', ')}` }, ...extras] },
        ];
      }
      return { role, content: [{ type: 'text', text: `${label}${m.text}${note}` }, ...extras] };
    })
    .flat();
}

// ---- asking the models ----

/** Who answers a message in a room: anyone @mentioned; otherwise its chat models (or its one model). */
export function whoAnswers(roomId, text = '') {
  const r = room(roomId);
  const named = r.members.filter((m) => new RegExp(`@(${m}|${AGENTS[m].name})\\b`, 'i').test(text));
  if (named.length) return named;
  if (r.members.length === 1) return r.members;
  return r.members.filter((m) => AGENTS[m].kind === 'chat');
}

/** What a generator is asked to make: the latest message in the room that isn't its own (without @mentions). */
function latestRequest(roomId, agentId) {
  const m = readLog(roomId).filter((x) => x.from !== agentId).at(-1);
  if (!m) throw new Error('nothing has been asked yet');
  return { text: m.text.replace(/@\w+/g, '').trim(), images: m.images ?? [] };
}

/**
 * Ask a model in a room to reply to the room as it stands (a chat model), or
 * to make what was last asked for (a generator; prompt overrides the request).
 * The reply is posted to the room and returned; a chat model's <request>s to
 * generators in the room are carried out after it, and their posts returned too.
 */
export async function ask(roomId, agentId, { extra, prompt, name, references, size } = {}) {
  const r = room(roomId);
  const agent = AGENTS[agentId];
  if (!agent || !r.members.includes(agentId)) throw new Error(`${agentId} is not in room ${roomId}`);
  // An outside agent reads the room and answers in its own time (through the online API).
  if (agent.kind === 'external') return [];
  if (agent.kind === 'chat') {
    const res = await call('chat/completions', {
      model: agent.model,
      messages: [{ role: 'system', content: systemPrompt(r, agent, extra) }, ...chatMessages(r, agent)],
      usage: { include: true },
    });
    const text = res.choices?.[0]?.message?.content?.trim() || '(no reply)';
    const posts = [post(roomId, agentId, text, { cost: res.usage?.cost })];
    for (const [, to, job] of text.matchAll(/<request to="([\w-]+)">([\s\S]*?)<\/request>/g)) {
      if (!r.members.includes(to) || !GENERATORS.has(AGENTS[to]?.kind)) continue;
      try {
        posts.push(...(await ask(roomId, to, { prompt: job.trim() })));
      } catch (e) {
        posts.push(post(roomId, to, `(error: ${e.message})`));
      }
    }
    return posts;
  }
  const req = prompt ? { text: prompt, images: references ?? [] } : latestRequest(roomId, agentId);
  const label = name ?? req.text.slice(0, 60);
  if (agent.kind === 'image') return [await renderImage(label, req.text, { roomId, agentId, references: references ?? req.images, size })];
  if (agent.kind === 'music') return [await makeMusic(r, agent, label, req.text)];
  if (agent.kind === 'voice') return [await makeVoice(r, agent, label, req.text)];
  if (agent.kind === 'pa') return [await makeAnnouncement(r, agent, label, req.text)];
  if (agent.kind === 'sfx') return [await makeSfx(r, agent, label, req.text)];
  if (agent.kind === 'tts') return [await makeElevenVoice(r, agent, label, req.text)];
  throw new Error(`${agentId}: unknown kind ${agent.kind}`);
}

function stamp() {
  return new Date().toISOString().replace(/\D/g, '').slice(0, 14);
}

function slug(s) {
  return s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'item';
}

/** Saves generated media into the room (images/ or audio/) and an inbox; returns the repo-relative path. */
function keep(r, kind, label, extension, bytes) {
  const file = `${slug(label)}-${stamp()}.${extension}`;
  const dir = path.join(r.abs, kind);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, file), bytes);
  const inbox = kind === 'images' ? ART_INBOX : SOUND_INBOX;
  fs.mkdirSync(inbox, { recursive: true });
  fs.copyFileSync(path.join(dir, file), path.join(inbox, file));
  return `${r.dir}/${kind}/${file}`;
}

/** 16-bit mono PCM as a WAV file. */
function wav(pcm, rate = 24000) {
  const h = Buffer.alloc(44);
  h.write('RIFF', 0);
  h.writeUInt32LE(36 + pcm.length, 4);
  h.write('WAVEfmt ', 8);
  h.writeUInt32LE(16, 16);
  h.writeUInt16LE(1, 20);
  h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate * 2, 28);
  h.writeUInt16LE(2, 32);
  h.writeUInt16LE(16, 34);
  h.write('data', 36);
  h.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([h, pcm]);
}

// ---- ElevenLabs: sound effects and character voices ----

const ELEVEN = 'https://api.elevenlabs.io/v1';

/** The ElevenLabs key, from the environment or (for processes started before it was saved) the saved Windows value. */
function elevenKey() {
  let key = process.env.ELEVENLABS_API_KEY;
  if (!key && process.platform === 'win32') {
    try {
      const out = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
      key = out.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)?.[1];
    } catch {}
  }
  if (!key) throw new Error('ELEVENLABS_API_KEY is not set');
  return key;
}

async function eleven(endpoint, body) {
  const res = await fetch(`${ELEVEN}/${endpoint}`, {
    method: 'POST',
    headers: { 'xi-api-key': elevenKey(), 'Content-Type': 'application/json', Accept: 'audio/mpeg' },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const json = await res.json().catch(() => ({}));
    throw new Error(`ElevenLabs ${endpoint.split('?')[0]} ${res.status}: ${json.detail?.message ?? JSON.stringify(json.detail ?? json)}`);
  }
  return Buffer.from(await res.arrayBuffer());
}

async function makeSfx(r, agent, label, prompt) {
  // "3 s" or "3 seconds" in the request sets the length (0.5-22 s); otherwise ElevenLabs decides.
  const m = prompt.match(/(\d+(?:\.\d+)?)\s*(?:s|sec|secs|seconds)\b/i);
  const duration = m ? Math.min(22, Math.max(0.5, Number(m[1]))) : undefined;
  const audio = await eleven('sound-generation', { text: prompt, ...(duration ? { duration_seconds: duration } : {}), prompt_influence: 0.5 });
  const file = keep(r, 'audio', label, 'mp3', audio);
  return post(r.id, agent.id, `Sound: ${label}${duration ? ` (${duration} s)` : ''}\n\nPrompt:\n${prompt}`, { attachments: [file], kind: 'sound' });
}

let voiceList = null;
async function voices() {
  if (voiceList) return voiceList;
  const res = await fetch(`${ELEVEN}/voices`, { headers: { 'xi-api-key': elevenKey() } });
  const json = await res.json();
  voiceList = (json.voices ?? []).map((v) => ({ id: v.voice_id, name: v.name }));
  return voiceList;
}

/** Which treatment a request's direction asks for (words outside the quotes). */
function effectFor(direction) {
  const d = direction.toLowerCase();
  if (/\b(dry|clean|no (effects?|fx))\b/.test(d)) return 'dry';
  if (/\b(pa|tannoy|loudspeaker|announcement|public address)\b/.test(d)) return 'pa';
  if (/\b(vox|radio|comms?|comm-bead|bead|crackl\w*|static|transmission|channel)\b/.test(d)) return 'vox';
  if (/\b(echo\w*|tunnel|cavern|hall|chapel|cathedral|basilica|sump|shaft|reverb)\b/.test(d)) return 'room';
  return 'dry';
}

async function makeElevenVoice(r, agent, label, prompt) {
  // Only words in double quotes are spoken; anything else is direction. No quotes: say so, don't read the message out.
  const quoted = [...prompt.matchAll(/"([^"]+)"|“([^”]+)”/g)].map((q) => q[1] ?? q[2]);
  if (!quoted.length) {
    return post(r.id, agent.id, 'I only speak words in double quotes; everything else is direction. For example: [voice: Brian] tired Enforcer on a crackling vox: "Curfew is in effect. [pause] Return to your hab." Direction words pick the treatment: vox/radio/static, PA/tannoy/announcement, echo/tunnel/chapel, or dry.', { kind: 'note' });
  }
  const direction = prompt.replace(/"[^"]*"|“[^”]*”/g, ' ');
  const pickedName = prompt.match(/\[voice:\s*([^\]]+)\]/i)?.[1]?.trim() ?? agent.voice ?? 'Daniel';
  const all = await voices();
  const voice = all.find((v) => v.name.toLowerCase().startsWith(pickedName.toLowerCase())) ?? all[0];
  if (!voice) throw new Error('no ElevenLabs voices available');
  const text = quoted.join(' ').trim();
  // Raw 24 kHz PCM (the effects work on that), from v3 if the account has it.
  let pcm;
  let model = agent.model ?? 'eleven_v3';
  try {
    pcm = await eleven(`text-to-speech/${voice.id}?output_format=pcm_24000`, { text, model_id: model });
  } catch {
    model = 'eleven_multilingual_v2';
    pcm = await eleven(`text-to-speech/${voice.id}?output_format=pcm_24000`, { text: text.replace(/\[[a-z ]+\]/gi, ''), model_id: model });
  }
  const dry = trim(pcm16ToFloat(pcm));
  const fx = effectFor(direction);
  const seed = Math.floor(Math.random() * 1e6);
  const wet = fx === 'vox' ? vox(dry, { wear: /\b(bad|broken|failing|faint|weak|crackling)\b/i.test(direction) ? 0.85 : 0.6, seed }) : fx === 'pa' ? paScene({ lines: [{ pause: 1 }] }, [dry], seed) : fx === 'room' ? space(dry, /\b(cathedral|basilica|cavern|vast|huge)\b/i.test(direction) ? 0.9 : 0.6) : dry;
  const file = keep(r, 'audio', label, 'wav', writeWav(wet));
  return post(r.id, agent.id, `Line: ${label}\n\nVoice: ${voice.name} (${model}); treatment: ${fx}\nSpoken: "${text}"\n\nRequest:\n${prompt}`, { attachments: [file], kind: 'sound' });
}

async function makeMusic(r, agent, label, prompt) {
  const res = await stream({ model: agent.model, messages: [{ role: 'user', content: prompt }], modalities: ['text', 'audio'] });
  if (!res.audio.length) throw new Error(`${agent.name} returned no audio${res.text ? `: ${res.text}` : ''}`);
  const file = keep(r, 'audio', label, 'mp3', res.audio);
  const said = res.text && !/^<instrumental>$/.test(res.text) ? `\n\n${res.text}` : '';
  return post(r.id, agent.id, `Clip: ${label}\n\nPrompt:\n${prompt}${said}`, { attachments: [file], kind: 'sound', cost: res.cost });
}

const VOICE_ACTOR = [
  'You are a voice actor recording lines for a grim, dark game. Perform the requested line or lines exactly as',
  'written, in character, with the delivery the request describes (accent, mood, volume, pace). Speak only the',
  'lines themselves: no greeting, no comments, no questions, nothing else. If the request gives no exact words,',
  'improvise one short line that fits it.',
].join(' ');

async function makeVoice(r, agent, label, prompt) {
  const res = await stream({
    model: agent.model,
    messages: [
      { role: 'system', content: VOICE_ACTOR },
      { role: 'user', content: `Record this:\n${prompt}` },
    ],
    modalities: ['text', 'audio'],
    audio: { voice: agent.voice ?? 'onyx', format: 'pcm16' },
  });
  if (!res.audio.length) throw new Error(`${agent.name} returned no audio${res.text ? `: ${res.text}` : ''}`);
  const file = keep(r, 'audio', label, 'wav', wav(res.audio));
  return post(r.id, agent.id, `Line: ${label}\n\nRequest:\n${prompt}\n\nSpoken: "${res.text}"`, { attachments: [file], kind: 'sound', cost: res.cost });
}

/**
 * Standing negatives appended to EVERY image-model prompt (renderImage, makeArt, art.mjs, art_request.mjs,
 * the room's image agent). The Developer, 2026-10-25: "we don't use [headsets], they look too weird".
 * No character ever wears a headset, visor band, ear piece or other head-mounted comms/sensor gear, even if a
 * reference image shows one (the old Hotaru / wing portraits do). Helmets and caps only when a prompt asks.
 */
export const NO_HEADGEAR =
  'Standing rule: no headset, no visor band, no ear pieces, no head-mounted gear on any character ' +
  '(no comms headsets, headbands, forehead bands, ear-mounted sensors or boom mics), even if a reference image ' +
  'shows one; hair is visible where such gear would be.';

export function withStandingRules(prompt) {
  return prompt.includes(NO_HEADGEAR) ? prompt : `${prompt.trim()}\n\n${NO_HEADGEAR}`;
}

/**
 * Render a prompt with the image model (a plain image maker: it sees only the
 * prompt and the references). The standing rules (NO_HEADGEAR) are appended. The PNG is posted to the room and copied to
 * art-inbox/. By default it's posted in the main room as Claude's request.
 */
export async function renderImage(name, prompt, { roomId = 'main', agentId, references = [], size } = {}) {
  const r = room(roomId);
  const model = AGENTS[agentId ?? 'image']?.model ?? 'openai/gpt-image-2';
  prompt = withStandingRules(prompt);
  const body = { model, prompt, output_format: 'png', quality: 'high' };
  if (size) body.size = size;
  if (references.length) body.input_references = references.map((ref) => ({ type: 'image_url', image_url: { url: dataUrl(ref) } }));
  const res = await call('images', body);
  const b64 = res.data?.[0]?.b64_json;
  if (!b64) throw new Error('image model returned no image');
  const file = keep(r, 'images', name, 'png', Buffer.from(b64, 'base64'));
  const msg = post(roomId, agentId ?? 'claude', `Image: ${name}\n\nPrompt:\n${prompt}`, { attachments: [file], kind: 'art', cost: res.usage?.cost });
  return Object.assign(msg, { inbox: path.join(ART_INBOX, path.basename(file)) });
}

const ART_INSTRUCTION = [
  'Claude has asked for art. Reply briefly with any notes for Claude and the Developer, then give the',
  'exact prompt for the image model inside <image_prompt>...</image_prompt>. The image model sees',
  'only that prompt and the reference images, nothing else from this room, so make the prompt',
  'complete: include the style block and backdrop line from the prompt pack, the layout, and what',
  'each sprite or tile is.',
  'Standing rule (the Developer): no character ever wears a headset, visor band, ear piece or any',
  'head-mounted gear; never put one in a prompt, even if a reference image shows one.',
].join(' ');

/**
 * Art request in the main room: GPT writes the prompt, the image model renders
 * it with the reference images, and the result is posted under GPT's name and
 * copied to art-inbox/.
 */
export async function makeArt(name, { references = [], size } = {}) {
  const r = room('main');
  const gpt = AGENTS.gpt;
  const res = await call('chat/completions', {
    model: gpt.model,
    messages: [{ role: 'system', content: systemPrompt(r, gpt, ART_INSTRUCTION) }, ...chatMessages(r, gpt)],
    usage: { include: true },
  });
  const plan = res.choices?.[0]?.message?.content?.trim() ?? '';
  const raw = plan.match(/<image_prompt>([\s\S]*?)<\/image_prompt>/)?.[1]?.trim();
  const prompt = raw ? withStandingRules(raw) : raw;
  if (!prompt) {
    post('main', 'gpt', plan || '(no reply)', { cost: res.usage?.cost });
    throw new Error('GPT did not include an <image_prompt>; its reply was posted to the room');
  }
  const body = { model: AGENTS.image?.model ?? 'openai/gpt-image-2', prompt, output_format: 'png', quality: 'high' };
  if (size) body.size = size;
  if (references.length) body.input_references = references.map((ref) => ({ type: 'image_url', image_url: { url: dataUrl(ref) } }));
  const img = await call('images', body);
  const b64 = img.data?.[0]?.b64_json;
  if (!b64) throw new Error('image model returned no image');
  const file = keep(r, 'images', name, 'png', Buffer.from(b64, 'base64'));
  const notes = plan.replace(/<image_prompt>[\s\S]*?<\/image_prompt>/, '').trim();
  const msg = post('main', 'gpt', `${notes}\n\nImage prompt used:\n${prompt}`, { attachments: [file], kind: 'art', cost: (res.usage?.cost ?? 0) + (img.usage?.cost ?? 0) });
  return { msg, inbox: `art-inbox/${path.basename(file)}` };
}

export function formatMessage(m) {
  const shared = [...(m.images ?? []), ...(m.audio ?? []), ...(m.files ?? [])];
  const att = shared.length ? `\n  attached: ${shared.join(', ')}` : '';
  const cost = m.cost !== undefined ? ` ($${m.cost.toFixed(4)})` : '';
  return `--- ${speaker(m.from)} · ${m.ts.slice(0, 16).replace('T', ' ')} · ${m.id}${cost}\n${m.text}${att}`;
}

// ---- PA announcements: a director's plan, the lines recorded dry, then a PA speaker in a vast hall ----

const DIRECTOR = [
  'You direct the recording of an in-game public-address announcement. Turn the request into a JSON plan:',
  '{"voice": one of "onyx", "ash", "echo", "sage", "verse", "ballad", "alloy", "coral", "shimmer" (onyx: deep male; ash: firm male;',
  'echo/verse: male; sage, coral, shimmer: female),',
  ' "lines": [{"text": the exact words to speak (keep the request\'s wording and ellipses), "delivery": one short line of',
  ' direction for the voice actor, "pause": seconds of silence after it (0.5-4), "after": [any of "static", "crackle"]}],',
  ' "intro": events before the first line, in order, from "static", "crackle", "click" (the speaker switching on),',
  ' "outro": events after the last line, from "crackle", "static", "click" (switching off),',
  ' "fx": {"wear": 0-1 how degraded the loudspeaker and amplifier are, "room": 0-1 how vast and echoing the space is,',
  ' "distance": 0-1 how far the listener is from the speaker, "bed": 0-1 how loud the background machinery is}}.',
  'One entry in lines per separately spoken sentence. Sound effects and directions are not lines. Reply with the JSON only.',
].join(' ');

async function makeAnnouncement(r, agent, label, prompt) {
  const res = await call('chat/completions', {
    model: agent.director ?? 'google/gemini-3.8-flash',
    messages: [
      { role: 'system', content: DIRECTOR },
      { role: 'user', content: prompt },
    ],
    response_format: { type: 'json_object' },
    usage: { include: true },
  });
  let cost = res.usage?.cost ?? 0;
  const raw = res.choices?.[0]?.message?.content ?? '';
  const plan = JSON.parse(raw.slice(raw.indexOf('{'), raw.lastIndexOf('}') + 1));
  if (!plan.lines?.length) throw new Error('the director found no lines to speak');
  const recordings = [];
  // With ElevenLabs, a British broadcaster's voice (the Developer asked for British or neutral, stern, not American).
  const elevenVoice = agent.engine === 'eleven' ? ((await voices()).find((v) => v.name.toLowerCase().startsWith(String(agent.elevenVoice ?? 'Daniel').toLowerCase())) ?? null) : null;
  for (const line of plan.lines) {
    if (elevenVoice) {
      const pcm = await eleven(`text-to-speech/${elevenVoice.id}?output_format=pcm_24000`, { text: line.text, model_id: 'eleven_v3' }).catch(() =>
        eleven(`text-to-speech/${elevenVoice.id}?output_format=pcm_24000`, { text: line.text, model_id: 'eleven_multilingual_v2' }),
      );
      recordings.push(trim(pcm16ToFloat(pcm)));
      plan.voice = elevenVoice.name;
      continue;
    }
    const take = await stream({
      model: agent.model,
      messages: [
        { role: 'system', content: VOICE_ACTOR },
        { role: 'user', content: `Delivery: ${line.delivery ?? 'stern, slow, deliberate'}. Leave a real pause at each ellipsis.\nRecord exactly this line:\n${line.text}` },
      ],
      modalities: ['text', 'audio'],
      audio: { voice: plan.voice ?? agent.voice ?? 'onyx', format: 'pcm16' },
    });
    if (!take.audio.length) throw new Error(`no audio for "${line.text}"`);
    cost += take.cost ?? 0;
    recordings.push(trim(pcm16ToFloat(take.audio)));
  }
  const mix = paScene(plan, recordings, Math.floor(Math.random() * 1e6));
  const file = keep(r, 'audio', label, 'wav', writeWav(mix));
  // The dry lines and the plan, so the mix can be redone without paying again (pa.mjs).
  const base = file.replace(/\.wav$/, '');
  plan.dry = recordings.map((rec, i) => {
    const dry = `${base}.dry${i + 1}.wav`;
    fs.writeFileSync(path.join(ROOT, dry), writeWav(rec));
    return dry;
  });
  fs.writeFileSync(path.join(ROOT, `${base}.plan.json`), JSON.stringify(plan, null, 2));
  const lines = plan.lines.map((l) => `"${l.text}" (${l.delivery ?? ''})`).join('\n');
  return post(r.id, agent.id, `Announcement: ${label}\n\n${lines}\n\nVoice ${plan.voice}; fx ${JSON.stringify(plan.fx ?? {})}\nPlan and dry lines: ${base}.plan.json`, { attachments: [file], kind: 'sound', cost });
}

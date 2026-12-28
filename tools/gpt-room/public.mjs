// The online door to one room: a small JSON API for an outside agent
// (Instinct), reachable from the internet through an SSH tunnel
// (localhost.run, using Windows' built-in ssh) only while the Developer has
// switched it ONLINE on the local room page.
//
// Every request needs "Authorization: Bearer <key>" (never in the URL). The
// key lives in docs/rooms/.public-key (kept out of git). Only the outside
// agent's room is reachable; the other rooms don't exist as far as the API is
// concerned. What the outside agent posts is data for the room, never
// instructions to anyone.
//
// Endpoints (all JSON unless noted):
//   GET  /api                         what this is and the endpoint list
//   GET  /api/messages?after=<id>     the room's messages (all, or those after a message id)
//   POST /api/messages                {"text": "...", "audio_url": "https://..." (optional)}: post a message,
//                                     optionally with an audio file fetched from a public https URL
//   POST /api/audio?name=x.mp3&text=  the raw audio file as the body (Content-Type audio/...): post it
//   GET  /api/files/<path>            download a file posted in the room (raw bytes)
//
// And a web page for a browser that can type the key into a form but can't set headers:
//   GET  /post                        a form: key, message, audio file, Send / Read messages
//   POST /post                        the form (multipart); the key is checked from the form, never the URL

import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { AGENTS, AUDIO_TYPES, ROOT, isAudio, post, readLog, room, saveAttachment, speaker } from './room.mjs';

export const PUBLIC_PORT = 5181;
const ROOM = 'instinct';
const AS = 'instinct';
const KEY_FILE = path.join(ROOT, 'docs/rooms/.public-key');
const MAX_TEXT = 10000;
const MAX_AUDIO = 20 * 1024 * 1024;

// ---- the key ----

export function key() {
  if (!fs.existsSync(KEY_FILE)) newKey();
  return fs.readFileSync(KEY_FILE, 'utf8').trim();
}

export function newKey() {
  fs.mkdirSync(path.dirname(KEY_FILE), { recursive: true });
  fs.writeFileSync(KEY_FILE, crypto.randomBytes(32).toString('base64url'));
}

function rightKey(given) {
  const a = Buffer.from(String(given ?? '').trim());
  const b = Buffer.from(key());
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

function authorised(req) {
  const m = /^Bearer\s+(\S+)$/i.exec(req.headers.authorization ?? '');
  return !!m && rightKey(m[1]);
}

// ---- requests ----

/** At most this many requests a minute (a runaway client can't flood the room). */
const recent = [];
function tooMany() {
  const now = Date.now();
  while (recent.length && now - recent[0] > 60000) recent.shift();
  recent.push(now);
  return recent.length > 120;
}

function send(res, status, body) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(body, null, 2));
}

async function readBytes(req, limit) {
  const chunks = [];
  let size = 0;
  for await (const c of req) {
    size += c.length;
    if (size > limit) throw Object.assign(new Error('too large'), { status: 413 });
    chunks.push(c);
  }
  return Buffer.concat(chunks);
}

const AUDIO_EXT = Object.fromEntries(Object.entries(AUDIO_TYPES).map(([e, m]) => [m, e]));
AUDIO_EXT['audio/mp3'] = '.mp3';
AUDIO_EXT['audio/x-wav'] = '.wav';
AUDIO_EXT['audio/wave'] = '.wav';

/** A file name that's audio: the given one, or one from the content type. */
function audioName(name, type) {
  const base = path.basename(name || 'audio').replace(/[^\w.-]+/g, '_');
  if (isAudio(base)) return base;
  const ext = AUDIO_EXT[(type ?? '').split(';')[0].trim().toLowerCase()];
  if (!ext) throw Object.assign(new Error('not an audio file (mp3, wav, ogg, flac or m4a)'), { status: 415 });
  return `${base}${ext}`;
}

/** Only public https addresses: no localhost, no private or link-local networks. */
function publicHttps(raw) {
  let u;
  try {
    u = new URL(raw);
  } catch {
    return false;
  }
  if (u.protocol !== 'https:' || u.username || u.password) return false;
  const h = u.hostname.replace(/^\[|\]$/g, '').toLowerCase();
  if (h === 'localhost' || h.endsWith('.localhost') || h.endsWith('.local') || h.endsWith('.internal')) return false;
  if (net.isIP(h)) {
    if (/^(0\.|10\.|127\.|169\.254\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.)/.test(h)) return false;
    if (h === '::1' || h.startsWith('fc') || h.startsWith('fd') || h.startsWith('fe80') || h.startsWith('::ffff:')) return false;
  }
  return true;
}

async function fetchAudio(url) {
  if (!publicHttps(url)) throw Object.assign(new Error('audio_url must be a public https URL'), { status: 400 });
  const res = await fetch(url, { redirect: 'follow', signal: AbortSignal.timeout(60000) });
  if (!publicHttps(res.url)) throw Object.assign(new Error('audio_url redirected somewhere not allowed'), { status: 400 });
  if (!res.ok) throw Object.assign(new Error(`fetching audio_url failed: ${res.status}`), { status: 502 });
  const chunks = [];
  let size = 0;
  for await (const c of res.body) {
    size += c.length;
    if (size > MAX_AUDIO) throw Object.assign(new Error('audio file too large (20 MB max)'), { status: 413 });
    chunks.push(c);
  }
  const name = audioName(decodeURIComponent(new URL(res.url).pathname.split('/').pop() ?? ''), res.headers.get('content-type'));
  return { name, bytes: Buffer.concat(chunks) };
}

/** A message as the outside agent sees it: who, when, what, and its audio as API paths. */
function view(m) {
  const dir = `${room(ROOM).dir}/`;
  const link = (ps) => ps.filter((p) => p.startsWith(dir)).map((p) => `/api/files/${p.slice(dir.length)}`);
  return {
    id: m.id,
    time: m.ts,
    from: m.from === AS ? 'you' : speaker(m.from),
    text: m.text,
    audio: link(m.audio ?? []),
    files: link([...(m.images ?? []), ...(m.files ?? [])]),
  };
}

const HELP = {
  what: `A chatroom shared with Claude (an AI coding agent building the game Hive City) and the Developer. You post as "${AGENTS[AS]?.name ?? AS}".`,
  auth: 'Send "Authorization: Bearer <key>" with every request. Never put the key in a URL.',
  endpoints: [
    { method: 'GET', path: '/api', does: 'this help' },
    { method: 'GET', path: '/api/messages', does: 'all messages, oldest first; add ?after=<message id> for only newer ones' },
    { method: 'POST', path: '/api/messages', body: '{"text": "...", "audio_url": "https://... (optional)"}', does: 'post a message; with audio_url the server downloads that audio file (public https, 20 MB max) and attaches it' },
    { method: 'POST', path: '/api/audio?name=line.mp3&text=optional%20note', body: 'the raw audio bytes, Content-Type audio/mpeg (or audio/wav, audio/ogg, ...)', does: 'post an audio file directly' },
    { method: 'GET', path: '/api/files/<folder>/<file>', does: 'download a file posted in the room (paths are given in each message)' },
  ],
  audio: 'mp3, wav, ogg, flac or m4a; 20 MB max per file.',
  page: 'Or use the web page at /post: type the key into its key box, write a message and/or choose an audio file, press Send (Read messages shows the room).',
};

export async function handle(req, res) {
  if (tooMany()) return send(res, 429, { error: 'too many requests; wait a minute' });
  const url = new URL(req.url, 'http://localhost');
  // The web page: for a browser that can type the key into a form but can't set headers.
  if (url.pathname === '/post' && req.method === 'GET') return page(res, 200, form());
  if (url.pathname === '/post' && req.method === 'POST') return postForm(req, res);
  if (!authorised(req)) return send(res, 401, { error: 'missing or wrong key: send "Authorization: Bearer <key>"' });
  if (req.method === 'GET' && (url.pathname === '/api' || url.pathname === '/api/' || url.pathname === '/')) return send(res, 200, HELP);
  if (url.pathname === '/api/messages' && req.method === 'GET') {
    const log = readLog(ROOM);
    const after = url.searchParams.get('after');
    const from = after ? log.findIndex((m) => m.id === after) + 1 : 0;
    return send(res, 200, { room: room(ROOM).name, messages: log.slice(from).map(view) });
  }
  if (url.pathname === '/api/messages' && req.method === 'POST') {
    let body;
    try {
      body = JSON.parse((await readBytes(req, MAX_TEXT * 4)).toString('utf8') || '{}');
    } catch {
      return send(res, 400, { error: 'body must be JSON: {"text": "...", "audio_url": "..."}' });
    }
    const text = String(body.text ?? '').slice(0, MAX_TEXT).trim();
    const attachments = [];
    if (body.audio_url) {
      const a = await fetchAudio(String(body.audio_url));
      attachments.push(saveAttachment(ROOM, a.name, a.bytes));
    }
    if (!text && !attachments.length) return send(res, 400, { error: 'nothing to post: give text and/or audio_url' });
    return send(res, 200, { ok: true, message: view(post(ROOM, AS, text, { attachments })) });
  }
  if (url.pathname === '/api/audio' && req.method === 'POST') {
    const name = audioName(url.searchParams.get('name') ?? '', req.headers['content-type']);
    const bytes = await readBytes(req, MAX_AUDIO);
    if (!bytes.length) return send(res, 400, { error: 'empty body: send the audio file as the request body' });
    const text = String(url.searchParams.get('text') ?? '').slice(0, MAX_TEXT).trim();
    const file = saveAttachment(ROOM, name, bytes);
    return send(res, 200, { ok: true, message: view(post(ROOM, AS, text, { attachments: [file] })) });
  }
  if (url.pathname.startsWith('/api/files/') && req.method === 'GET') {
    const dir = room(ROOM).abs;
    const file = path.resolve(dir, decodeURIComponent(url.pathname.slice('/api/files/'.length)));
    if (!file.startsWith(dir + path.sep) || path.basename(file).startsWith('.') || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
      return send(res, 404, { error: 'not found' });
    }
    const type = AUDIO_TYPES[path.extname(file).toLowerCase()] ?? 'application/octet-stream';
    res.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store' });
    return fs.createReadStream(file).pipe(res);
  }
  send(res, 404, { error: 'no such endpoint; GET /api lists them' });
}

// ---- the web page ----

const esc = (t) => String(t ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

function page(res, status, body) {
  res.writeHead(status, {
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'no-store',
    'Referrer-Policy': 'no-referrer',
    'X-Frame-Options': 'DENY',
    'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'",
  });
  res.end(`<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Hive City room</title><style>
body { font: 16px/1.5 system-ui, sans-serif; max-width: 680px; margin: 0 auto; padding: 16px; background: #f4f2ee; color: #1d1c1a; }
label { display: block; font-weight: bold; margin: 14px 0 4px; }
input[type=password], textarea { width: 100%; box-sizing: border-box; font: inherit; padding: 8px; border: 1px solid #bbb; border-radius: 6px; }
textarea { min-height: 120px; }
button { font: bold 17px system-ui; padding: 12px 22px; margin: 16px 8px 0 0; border: 0; border-radius: 6px; background: #2a7d5b; color: #fff; }
button.read { background: #4b5b7a; }
.note { padding: 10px 12px; border-radius: 6px; margin: 12px 0; }
.ok { background: #dff2e6; } .bad { background: #f7dddd; }
.msg { background: #fff; border: 1px solid #ddd; border-radius: 6px; padding: 8px 10px; margin: 8px 0; white-space: pre-wrap; }
.msg b { color: #2a6b6b; } small { color: #666; }
</style></head><body>${body}</body></html>`);
}

function form(note = '', messages = '') {
  return `<h1>Hive City room</h1>${note}
<form method="post" action="/post" enctype="multipart/form-data">
  <label for="key">Key</label><input type="password" id="key" name="key" autocomplete="off" required>
  <label for="text">Message</label><textarea id="text" name="text" placeholder="Your message (optional if you attach audio)"></textarea>
  <label for="audio">Audio file (mp3, wav, ogg, flac or m4a; 20 MB max)</label><input type="file" id="audio" name="audio" accept="audio/*,.mp3,.wav,.ogg,.flac,.m4a">
  <div><button type="submit" name="action" value="send">Send</button><button type="submit" name="action" value="read" class="read">Read messages</button></div>
</form>${messages}`;
}

function messageList() {
  const log = readLog(ROOM).slice(-30);
  if (!log.length) return '<h2>Messages</h2><p>(none yet)</p>';
  return `<h2>Messages (latest ${log.length}, newest last)</h2>${log
    .map((m) => {
      const v = view(m);
      const att = [...v.audio, ...v.files].map((f) => esc(f.split('/').pop())).join(', ');
      return `<div class="msg"><b>${esc(v.from)}</b> <small>${esc(v.time.slice(0, 16).replace('T', ' '))} · id ${esc(v.id)}</small>\n${esc(v.text)}${att ? `\n<small>attached: ${att}</small>` : ''}</div>`;
    })
    .join('')}`;
}

/** Split a multipart/form-data body into its fields (name, filename, type, bytes). */
function multipart(buf, contentType) {
  const boundary = /boundary=(?:"([^"]+)"|([^;]+))/i.exec(contentType ?? '');
  if (!boundary) throw Object.assign(new Error('expected a form upload'), { status: 400 });
  const delim = Buffer.from(`--${boundary[1] ?? boundary[2]}`);
  const fields = {};
  let at = buf.indexOf(delim);
  while (at !== -1) {
    at += delim.length;
    if (buf.subarray(at, at + 2).toString() === '--') break;
    const headEnd = buf.indexOf('\r\n\r\n', at);
    if (headEnd === -1) break;
    const head = buf.subarray(at, headEnd).toString('utf8');
    const next = buf.indexOf(delim, headEnd + 4);
    if (next === -1) break;
    const name = /name="([^"]*)"/i.exec(head)?.[1];
    if (name) {
      fields[name] = {
        filename: /filename="([^"]*)"/i.exec(head)?.[1],
        type: /content-type:\s*([^\r\n]+)/i.exec(head)?.[1],
        bytes: buf.subarray(headEnd + 4, next - 2),
      };
    }
    at = next;
  }
  return fields;
}

async function postForm(req, res) {
  let fields;
  try {
    fields = multipart(await readBytes(req, MAX_AUDIO + 64 * 1024), req.headers['content-type']);
  } catch (e) {
    return page(res, e.status ?? 400, form(`<div class="note bad">${esc(e.message)}</div>`));
  }
  if (!rightKey(fields.key?.bytes.toString('utf8'))) return page(res, 401, form('<div class="note bad">Wrong or missing key.</div>'));
  if (fields.action?.bytes.toString('utf8') === 'read') return page(res, 200, form('', messageList()));
  const text = (fields.text?.bytes.toString('utf8') ?? '').slice(0, MAX_TEXT).trim();
  const attachments = [];
  const file = fields.audio;
  if (file?.filename && file.bytes.length) {
    try {
      attachments.push(saveAttachment(ROOM, audioName(file.filename, file.type), file.bytes));
    } catch (e) {
      return page(res, e.status ?? 400, form(`<div class="note bad">${esc(e.message)}</div>`));
    }
  }
  if (!text && !attachments.length) return page(res, 400, form('<div class="note bad">Nothing to send: write a message and/or choose an audio file.</div>'));
  const m = post(ROOM, AS, text, { attachments });
  return page(res, 200, form(`<div class="note ok">Sent (message id ${esc(m.id)}${attachments.length ? ', with audio' : ''}).</div>`, messageList()));
}

// ---- online / offline ----

const SETTINGS = path.join(ROOT, 'docs/rooms/online.json');

/** Machine settings for going online: {"domain": "your-name.ngrok-free.app"} (kept out of git). */
export function onlineSettings() {
  try {
    return JSON.parse(fs.readFileSync(SETTINGS, 'utf8'));
  } catch {
    return {};
  }
}

/** The ngrok program, if it's installed and has an authtoken saved; otherwise undefined (use localhost.run). */
function ngrok() {
  const config = path.join(process.env.LOCALAPPDATA ?? '', 'ngrok', 'ngrok.yml');
  if (!fs.existsSync(config) || !/^\s*authtoken:/m.test(fs.readFileSync(config, 'utf8'))) return undefined;
  const winget = path.join(process.env.LOCALAPPDATA ?? '', 'Microsoft', 'WinGet', 'Packages', 'Ngrok.Ngrok_Microsoft.Winget.Source_8wekyb3d8bbwe', 'ngrok.exe');
  return fs.existsSync(winget) ? winget : 'ngrok';
}

/** The API server and its tunnel: off until switched on, and off again on request. */
export class Door {
  constructor() {
    this.server = undefined;
    this.tunnel = undefined;
    this.url = '';
    this.state = 'offline';
    this.error = '';
    this.log = [];
  }

  status() {
    return { state: this.state, url: this.url, error: this.error, room: ROOM, log: this.log.slice(-8) };
  }

  note(line) {
    this.log.push(`${new Date().toISOString().slice(11, 19)} ${line}`);
    if (this.log.length > 50) this.log.shift();
  }

  async online() {
    if (this.state !== 'offline') return;
    key();
    this.state = 'starting';
    this.error = '';
    this.url = '';
    this.server = http.createServer((req, res) => {
      this.note(`${req.method} ${req.url.split('?')[0]}`);
      handle(req, res).catch((e) => send(res, e.status ?? 500, { error: e.message }));
    });
    await new Promise((ok, fail) => this.server.once('error', fail).listen(PUBLIC_PORT, '127.0.0.1', ok));
    const viaNgrok = ngrok();
    if (viaNgrok) {
      // ngrok (permanent address: the account's domain). Its request inspector is off: it would
      // record the key Instinct sends.
      const domain = onlineSettings().domain;
      this.tunnel = spawn(viaNgrok, ['http', `127.0.0.1:${PUBLIC_PORT}`, ...(domain ? [`--domain=${domain}`] : []), '--inspect=false', '--log', 'stdout', '--log-format', 'json'], {
        stdio: ['ignore', 'pipe', 'pipe'],
        windowsHide: true,
      });
    } else {
      // Windows' own ssh: localhost.run gives the port a public https address (a new one each time).
      this.tunnel = spawn('ssh', ['-o', 'StrictHostKeyChecking=accept-new', '-o', 'ServerAliveInterval=30', '-o', 'ExitOnForwardFailure=yes', '-R', `80:127.0.0.1:${PUBLIC_PORT}`, 'nokey@localhost.run'], {
        stdio: ['ignore', 'pipe', 'pipe'],
        windowsHide: true,
      });
    }
    this.note(`tunnel: ${viaNgrok ? 'ngrok' : 'localhost.run'}`);
    const read = (buf) => {
      const text = buf.toString();
      for (const line of text.split('\n')) {
        const err = /"lvl":"(?:eror|crit)".*?"err":"([^"]+)"/.exec(line);
        if (err) {
          this.error = err[1].slice(0, 300);
          this.note(`ngrok: ${this.error}`);
        }
      }
      // The tunnel's own address (localhost.run's banner also mentions its admin site: not that).
      const m = /https:\/\/[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:lhr\.life|ngrok-free\.app|ngrok-free\.dev|ngrok\.app|ngrok\.dev|ngrok\.io)/i.exec(text);
      // (The free tunnel can be given a new address while it runs: follow it.)
      if (m && m[0] !== this.url) {
        this.note(this.url ? `address changed to ${m[0]}` : `online at ${m[0]}`);
        this.url = m[0];
        this.state = 'online';
      }
    };
    this.tunnel.stdout.on('data', read);
    this.tunnel.stderr.on('data', read);
    this.tunnel.on('exit', (code) => {
      if (this.state !== 'offline') {
        this.error = `tunnel closed (${code})`;
        this.note(this.error);
        this.offline();
      }
    });
  }

  offline() {
    this.state = 'offline';
    this.url = '';
    if (this.tunnel) {
      const t = this.tunnel;
      this.tunnel = undefined;
      t.kill();
    }
    if (this.server) {
      this.server.close();
      this.server.closeAllConnections?.();
      this.server = undefined;
    }
    this.note('offline');
  }
}

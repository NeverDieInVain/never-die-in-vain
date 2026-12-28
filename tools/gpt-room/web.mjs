// The rooms in a browser: read each room's chatlog, post as the Developer,
// ask the models, make rooms, edit each room's brief.
// Run: node tools/gpt-room/web.mjs, then open http://localhost:5180

import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Door, key, newKey } from './public.mjs';
import { AGENTS, AUDIO_TYPES, IMAGE_TYPES, ROOT, ask, briefFile, createRoom, isAttachable, post, readLog, room, rooms, saveAttachment, whoAnswers } from './room.mjs';

const PORT = Number(process.argv[2]) || 5180;
const HERE = path.dirname(fileURLToPath(import.meta.url));
const MIME = { ...IMAGE_TYPES, ...AUDIO_TYPES, '.pdf': 'application/pdf' };

/** The online door for the outside agent's room: starts OFFLINE every time. */
const door = new Door();
for (const sig of ['SIGINT', 'SIGTERM', 'exit']) process.on(sig, () => { door.offline(); if (sig !== 'exit') process.exit(0); });

/** Models at work, by room: "room/agent". */
const busy = new Set();

function send(res, status, body, type = 'application/json') {
  res.writeHead(status, { 'Content-Type': type, 'Cache-Control': 'no-store' });
  res.end(type === 'application/json' ? JSON.stringify(body) : body);
}

async function readBytes(req) {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return Buffer.concat(chunks);
}

async function readBody(req) {
  return JSON.parse((await readBytes(req)).toString('utf8') || '{}');
}

/** Ask models in turn (each sees the replies before it), in the background. */
function answer(roomId, ids) {
  const todo = ids.filter((id) => !busy.has(`${roomId}/${id}`));
  for (const id of todo) busy.add(`${roomId}/${id}`);
  (async () => {
    for (const id of todo) {
      try {
        await ask(roomId, id);
      } catch (e) {
        post(roomId, id, `(error: ${e.message})`);
      } finally {
        busy.delete(`${roomId}/${id}`);
      }
    }
  })();
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);
  // Only this page may post: blocks other websites from writing to the rooms
  // (or spending API credit) through the browser.
  if (req.method === 'POST' && req.headers.origin !== `http://localhost:${PORT}` && req.headers.origin !== `http://127.0.0.1:${PORT}`) {
    return send(res, 403, { error: 'forbidden origin' });
  }
  const roomId = url.searchParams.get('room') ?? 'main';
  try {
    if (req.method === 'GET' && url.pathname === '/') {
      return send(res, 200, fs.readFileSync(path.join(HERE, 'room.html')), 'text/html; charset=utf-8');
    }
    // ONLINE / OFFLINE, and the key (shown only to this local page, never sent anywhere else).
    if (req.method === 'GET' && url.pathname === '/api/online') return send(res, 200, door.status());
    if (req.method === 'POST' && url.pathname === '/api/online') {
      const { on } = await readBody(req);
      if (on) await door.online();
      else door.offline();
      return send(res, 200, door.status());
    }
    if (req.method === 'POST' && url.pathname === '/api/key') return send(res, 200, { key: key() });
    if (req.method === 'POST' && url.pathname === '/api/key/new') {
      newKey();
      return send(res, 200, { ok: true });
    }
    if (req.method === 'GET' && url.pathname === '/api/rooms') {
      const list = Object.keys(rooms()).map((id) => {
        const r = room(id);
        const log = readLog(id);
        return { id, name: r.name, members: r.members, count: log.length, last: log.at(-1)?.ts };
      });
      const agents = Object.values(AGENTS).map(({ id, name, kind, model, colour, about, role }) => ({ id, name, kind, model, colour, about: about ?? role }));
      return send(res, 200, { rooms: list, agents });
    }
    if (req.method === 'POST' && url.pathname === '/api/rooms') {
      const { name, members } = await readBody(req);
      if (!name?.trim()) return send(res, 400, { error: 'name the room' });
      return send(res, 200, { id: createRoom(name, members ?? []).id });
    }
    // Every room in one timeline (just for the Developer to read; the models still see only their own rooms).
    if (req.method === 'GET' && url.pathname === '/api/log' && roomId === '__all') {
      const messages = Object.keys(rooms())
        .flatMap((id) => readLog(id).map((m) => ({ ...m, room: id, roomName: room(id).name })))
        .sort((a, b) => a.ts.localeCompare(b.ts));
      const working = [...busy].map((b) => b.split('/')[1]);
      return send(res, 200, { messages, working });
    }
    if (req.method === 'GET' && url.pathname === '/api/log') {
      const working = [...busy].filter((b) => b.startsWith(`${roomId}/`)).map((b) => b.split('/')[1]);
      return send(res, 200, { messages: readLog(roomId), working });
    }
    if (req.method === 'GET' && url.pathname === '/api/brief') {
      const file = briefFile(roomId);
      return send(res, 200, { text: fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '' });
    }
    if (req.method === 'POST' && url.pathname === '/api/brief') {
      const { text } = await readBody(req);
      fs.mkdirSync(path.dirname(briefFile(roomId)), { recursive: true });
      fs.writeFileSync(briefFile(roomId), text);
      return send(res, 200, { ok: true });
    }
    if (req.method === 'POST' && url.pathname === '/api/say') {
      const { text, ask: askIds, attachments = [] } = await readBody(req);
      if (!text?.trim() && !attachments.length) return send(res, 400, { error: 'empty message' });
      // The page attaches only files it uploaded, never arbitrary paths on disk.
      const uploads = new RegExp(`^${room(roomId).dir.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}/attachments/[\\w.-]+$`);
      if (attachments.some((a) => !uploads.test(a))) return send(res, 400, { error: 'attachments must be uploaded through the page' });
      post(roomId, 'user', text?.trim() ?? '', { attachments });
      const who = (askIds ?? whoAnswers(roomId, text)).filter((id) => room(roomId).members.includes(id));
      answer(roomId, who);
      return send(res, 200, { ok: true, asked: who });
    }
    if (req.method === 'POST' && url.pathname === '/api/ask') {
      // Ask a model again (e.g. another take from a generator) without a new message.
      const { agent } = await readBody(req);
      if (!room(roomId).members.includes(agent)) return send(res, 400, { error: `${agent} is not in this room` });
      answer(roomId, [agent]);
      return send(res, 200, { ok: true });
    }
    if (req.method === 'POST' && url.pathname === '/api/upload') {
      const name = url.searchParams.get('name') ?? 'file';
      return send(res, 200, { path: saveAttachment(roomId, name, await readBytes(req)) });
    }
    // Files referenced by the logs, limited to files inside the repo.
    if (req.method === 'GET' && url.pathname.startsWith('/file/')) {
      const file = path.resolve(ROOT, decodeURIComponent(url.pathname.slice(6)));
      const mime = MIME[path.extname(file).toLowerCase()] ?? (isAttachable(file) ? 'text/plain; charset=utf-8' : null);
      if (!file.startsWith(ROOT + path.sep) || !mime || !fs.existsSync(file)) return send(res, 404, { error: 'not found' });
      res.writeHead(200, { 'Content-Type': mime });
      return fs.createReadStream(file).pipe(res);
    }
    send(res, 404, { error: 'not found' });
  } catch (e) {
    send(res, 500, { error: e.message });
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`Rooms: http://localhost:${PORT}`);
  // --online: go online straight away (used by keep-online.mjs, so the outside agent can always reach its room).
  if (process.argv.includes('--online')) door.online().then(() => console.log('Online:', door.status().url), (e) => console.log('Could not go online:', e.message));
});

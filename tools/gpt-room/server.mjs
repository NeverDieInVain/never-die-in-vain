// MCP server that gives Claude Code access to the rooms (GPT, Gemini, the image, music and voice models).

import fs from 'node:fs';
import path from 'node:path';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { z } from 'zod';
import { makeModel } from './meshy.mjs';
import { AGENTS, IMAGE_TYPES, ROOT, ask, formatMessage, makeArt, markSeen, post, readLog, room, rooms, unseen, whoAnswers } from './room.mjs';

const server = new McpServer({ name: 'gpt-room', version: '0.2.0' });

const text = (t) => ({ content: [{ type: 'text', text: t }] });
const roomArg = z.string().default('main').describe('Room id (room_list shows them)');

/** Messages as text, with the most recent images as pictures (audio and other files are listed by path). */
function show(msgs, images = 4) {
  const content = [{ type: 'text', text: msgs.map(formatMessage).join('\n\n') }];
  for (const img of msgs.flatMap((m) => m.images ?? []).slice(-images)) {
    const file = path.join(ROOT, img);
    if (!fs.existsSync(file)) continue;
    content.push({ type: 'text', text: img }, { type: 'image', data: fs.readFileSync(file).toString('base64'), mimeType: IMAGE_TYPES[path.extname(file).toLowerCase()] });
  }
  return { content };
}

/** Developer messages posted meanwhile in a room, so marking it seen doesn't swallow them. */
function fromDeveloper(roomId) {
  const fresh = unseen(roomId).filter((m) => m.from === 'user');
  markSeen(roomId);
  return fresh.length ? `\n\nAlso new from the Developer:\n\n${fresh.map(formatMessage).join('\n\n')}` : '';
}

server.registerTool(
  'room_list',
  {
    description: 'List the rooms: who is in each (models and what they do), and how many messages Claude has not read yet.',
    inputSchema: {},
  },
  async () => {
    const lines = Object.keys(rooms()).map((id) => {
      const r = room(id);
      const who = r.members.map((m) => `${AGENTS[m].name} (${m}: ${AGENTS[m].kind}, ${AGENTS[m].model})`).join(', ');
      return `- ${id} "${r.name}": ${who}; ${unseen(id).length} unread`;
    });
    return text(lines.join('\n'));
  },
);

server.registerTool(
  'room_read',
  {
    description: 'Read the latest messages in a room. The most recent images are returned as pictures; audio and other files are listed by path.',
    inputSchema: { room: roomArg, count: z.number().int().min(1).max(200).default(10) },
  },
  async ({ room: roomId, count }) => {
    const log = readLog(roomId).slice(-count);
    markSeen(roomId);
    return log.length ? show(log) : text('(the room is empty)');
  },
);

server.registerTool(
  'room_post',
  {
    description:
      'Post a message to a room as Claude and get replies. Only that room\'s members see it. By default its chat models ' +
      'answer (or its only model); name others with @id in the message, or list them in ask. A generator (image, music, ' +
      'voice) treats the message as its prompt. Models see the room\'s brief, recent log and attachments, not the repo, so ' +
      'attach what they need. Their views are advice; the Developer decides.',
    inputSchema: {
      room: roomArg,
      message: z.string().min(1),
      attachments: z.array(z.string()).default([]).describe('Images, audio, text/code/markdown/json or PDF. Repo-relative or absolute paths.'),
      ask: z.array(z.string()).optional().describe('Agent ids to answer (default: @mentioned, else the chat models); [] to post without replies'),
    },
  },
  async ({ room: roomId, message, attachments, ask: askIds }) => {
    post(roomId, 'claude', message, { attachments });
    const who = askIds ?? whoAnswers(roomId, message);
    const replies = [];
    for (const id of who) {
      try {
        replies.push(...(await ask(roomId, id)));
      } catch (e) {
        replies.push(post(roomId, id, `(error: ${e.message})`));
      }
    }
    const extra = fromDeveloper(roomId);
    if (!replies.length) return text(`Posted.${extra}`);
    const out = show(replies);
    out.content[0].text += extra;
    return out;
  },
);

server.registerTool(
  'room_request_sound',
  {
    description:
      'Make a sound: SFX (ElevenLabs sound effects: gunshots, claws, doors, machinery, up to ~20 s; say "3 s" for length), ' +
      'Eleven (ElevenLabs character voices: exact words in double quotes, [voice: Name] to pick a voice, v3 tags like [whispers]), ' +
      'Lyria (music, ambience and sound beds, ~30 s MP3), Voice (spoken lines, barks: WAV) or PA (a public-address ' +
      'announcement: planned, recorded dry, then put through a worn horn speaker in a vast hall with static and machinery: WAV). ' +
      'The prompt goes to the model as it is, so make it complete. The file is posted to the room and copied to sound-inbox/.',
    inputSchema: {
      prompt: z.string().min(1),
      name: z.string().min(1).describe('Short file name, e.g. "ganger-bark-arbites"'),
      agent: z.enum(['sfx', 'eleven', 'lyria', 'voice', 'pa']).default('lyria'),
      room: z.string().optional().describe('Room to post in (default: the agent\'s private room)'),
    },
  },
  async ({ prompt, name, agent, room: roomId }) => {
    const id = roomId ?? agent;
    post(id, 'claude', `@${agent} ${prompt}`, { kind: 'sound-request' });
    const [msg] = await ask(id, agent, { prompt, name });
    markSeen(id);
    return text(`${formatMessage(msg)}\n\nCopied to sound-inbox/${path.basename(msg.audio[0])}`);
  },
);

server.registerTool(
  'room_request_art',
  {
    description:
      'Ask GPT for art in the main room: GPT writes the image prompt, the image model renders it, and the PNG is posted ' +
      'to the room and copied to art-inbox/. The Developer has pre-approved art spending: request art whenever the game needs it.',
    inputSchema: {
      brief: z.string().min(1).describe('What is needed: subject, sheet layout, variants, how it will be used'),
      name: z.string().min(1).describe('Short descriptive name for the file, e.g. "noble-spire-floors"'),
      references: z.array(z.string()).default(['docs/art/visual-reference.webp']).describe('Reference images (repo-relative) sent to both GPT and the image model'),
      size: z.string().optional().describe('e.g. "1536x1024"; omit for the model default'),
    },
  },
  async ({ brief, name, references, size }) => {
    post('main', 'claude', `Art request: ${brief}`, { attachments: references, kind: 'art-request' });
    const { msg, inbox } = await makeArt(name, { references, size });
    markSeen('main');
    const out = show([msg], 1);
    out.content[0].text += `\n\nCopied to ${inbox}`;
    return out;
  },
);

server.registerTool(
  'room_request_model',
  {
    description:
      'Make a 3D model with Meshy (meshy.ai): from a reference image (image to 3D) or a text prompt (text to 3D). ' +
      'The raw textured GLB lands in models-inbox/ (ignored by Godot and git) with a thumbnail, posted to the main room. ' +
      'Raw Meshy meshes are dense: every model goes through the Blender cleanup (decimate to a budget, LODs, painterly ' +
      're-bake) before the game uses it. Costs Meshy credits (the Developer approved Meshy use).',
    inputSchema: {
      name: z.string().min(1).describe('Short file name, e.g. "pilot-female-concept"'),
      image: z.string().optional().describe('Reference image (repo-relative or absolute): image to 3D'),
      prompt: z.string().optional().describe('Text prompt: text to 3D (when there is no image)'),
      polycount: z.number().int().min(1000).max(300000).default(30000).describe("Meshy's remesh target (triangles)"),
      topology: z.enum(['triangle', 'quad']).default('triangle'),
      pbr: z.boolean().default(false),
      note: z.string().optional().describe('What it is for (posted with the request)'),
    },
  },
  async ({ name, image, prompt, polycount, topology, pbr, note }) => {
    if (!image && !prompt) return text('Give an image or a prompt.');
    const abs = image ? (path.isAbsolute(image) ? image : path.join(ROOT, image)) : undefined;
    post('main', 'claude', `Model request (Meshy, ${abs ? 'image to 3D' : 'text to 3D'}): ${note ?? prompt ?? name}`, { attachments: abs ? [abs] : [], kind: 'model-request' });
    const out = path.join(ROOT, 'models-inbox');
    const r = await makeModel(name, { image: abs, prompt, outDir: out, polycount, topology, pbr });
    const kb = Math.round(fs.statSync(r.glb).size / 1024);
    post('main', 'meshy', `Model ready: models-inbox/${path.basename(r.glb)} (${kb} KB, Meshy task ${r.task}). Raw: Blender cleanup next.`, { attachments: r.thumb ? [r.thumb] : [], kind: 'model' });
    markSeen('main');
    return text(`Saved models-inbox/${path.basename(r.glb)} (${kb} KB)${r.thumb ? ` and thumbnail models-inbox/${path.basename(r.thumb)}` : ''}. Meshy task ${r.task}.`);
  },
);

await server.connect(new StdioServerTransport());

// Render an image from our own prompt (GPT's image model as a plain image maker; no chat).
//   node tools/gpt-room/art.mjs <name> <size|-> <prompt file> [reference images...]
// The PNG goes to art-inbox/<name>-<stamp>.png (and the room's images, with the prompt posted).

import fs from 'node:fs';
import path from 'node:path';
import { renderImage } from './room.mjs';

const [name, size, promptFile, ...refs] = process.argv.slice(2);
if (!name || !promptFile) {
  console.log('usage: art.mjs <name> <size|-> <prompt file> [reference images...]');
  process.exit(1);
}
const prompt = fs.readFileSync(promptFile, 'utf8').trim();
const { inbox } = await renderImage(name, prompt, { references: refs, size: size === '-' ? undefined : size });
console.log(path.resolve(inbox));

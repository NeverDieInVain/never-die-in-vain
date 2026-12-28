// Renders art with the room's image model (GPT) using a reference image, posts it to the main room
// and copies it to art-inbox/. Usage: node tools/art_request.mjs <jobs.json>
// jobs.json: { "references": [...], "items": [{ "name", "prompt", "size": "1024x1536", "refs"?: per-item references }] }

import { readFileSync } from 'node:fs';
import { renderImage } from './gpt-room/room.mjs';

const jobs = JSON.parse(readFileSync(process.argv[2], 'utf8'));
await Promise.all(jobs.items.map(async (job) => {
  try {
    const msg = await renderImage(job.name, job.prompt, { references: job.refs ?? jobs.references ?? [], size: job.size });
    console.log(`made ${job.name} -> ${msg.inbox}`);
  } catch (e) {
    console.log(`FAILED ${job.name}: ${e.message}`);
  }
}));

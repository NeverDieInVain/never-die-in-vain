// Keeps the room page running and online, restarting it if it ever stops.
// Started outside any Claude session so session time limits can't stop it:
//   node tools/gpt-room/keep-online.mjs
// Log: docs/rooms/server.log. To stop it, end the "node" process running keep-online.mjs (Task Manager), or
// press GO OFFLINE on http://localhost:5180 to just take the online link down (this keeper won't force it back up).

import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '../..');
const LOG = path.join(ROOT, 'docs/rooms/server.log');
const log = (line) => fs.appendFileSync(LOG, `${new Date().toISOString()} ${line}\n`);

function run() {
  log('starting room page (online)');
  const child = spawn(process.execPath, [path.join(HERE, 'web.mjs'), '5180', '--online'], { cwd: ROOT, stdio: ['ignore', 'pipe', 'pipe'] });
  child.stdout.on('data', (d) => log(`out: ${String(d).trim()}`));
  child.stderr.on('data', (d) => log(`err: ${String(d).trim()}`));
  child.on('exit', (code) => {
    log(`room page exited (${code}); restarting in 5 s`);
    setTimeout(run, 5000);
  });
}
run();

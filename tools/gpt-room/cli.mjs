// Command line for the rooms.
//   node tools/gpt-room/cli.mjs rooms                              list the rooms and who's in them
//   node tools/gpt-room/cli.mjs log [n] [--room id]                show the last n messages
//   node tools/gpt-room/cli.mjs say "text" [file ...] [--room id]  post as the Developer and get replies
//   node tools/gpt-room/cli.mjs note "text" [file ...] [--room id] post as the Developer without replies
// (the room defaults to main; @name in the text asks that model)

import { AGENTS, ask, formatMessage, post, readLog, room, rooms, whoAnswers } from './room.mjs';

const argv = process.argv.slice(2);
const at = argv.indexOf('--room');
const roomId = at >= 0 ? argv.splice(at, 2)[1] : 'main';
const [cmd, ...args] = argv;

if (cmd === 'rooms') {
  for (const id of Object.keys(rooms())) console.log(`${id}: ${room(id).name} (${room(id).members.map((m) => AGENTS[m].name).join(', ')})`);
} else if (cmd === 'log') {
  const n = Number(args[0] ?? 10);
  for (const m of readLog(roomId).slice(-n)) console.log(formatMessage(m) + '\n');
} else if (cmd === 'say' || cmd === 'note') {
  const [text, ...files] = args;
  if (!text) throw new Error('nothing to say');
  console.log(formatMessage(post(roomId, 'user', text, { attachments: files })) + '\n');
  if (cmd === 'say') {
    for (const id of whoAnswers(roomId, text)) for (const m of await ask(roomId, id)) console.log(formatMessage(m) + '\n');
  }
} else {
  console.log('usage: rooms | log [n] | say "text" [files...] | note "text" [files...]   (add --room id; default main)');
}

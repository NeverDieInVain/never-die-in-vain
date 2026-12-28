// Tells Claude Code about room messages it hasn't seen.
//   node tools/gpt-room/unread.mjs            print unseen messages from the models and the Developer in every room,
//                                              and mark them seen (run by the SessionStart and UserPromptSubmit hooks)
//   node tools/gpt-room/unread.mjs --follow   keep running and print each new Developer message, and each
//                                              message with @claude in it from an agent that posts in its own
//                                              time (Codex, an outside agent)
//                                              (for watching the rooms during a session)
//   node tools/gpt-room/unread.mjs --follow --once   the same, but stop after the first one (a background
//                                              command that ends wakes Claude Code)

import { AGENTS, formatMessage, markSeen, readLog, room, rooms, unseen } from './room.mjs';

const ids = Object.keys(rooms());

/** A post asking for Claude from an agent that isn't answering one of Claude's own room_posts: those replies come back on their own. */
const callsClaude = (m) =>
  m.from !== 'claude' && m.from !== 'user' && (!AGENTS[m.from] || AGENTS[m.from].kind === 'external') && /@claude\b/i.test(m.text ?? '');

if (process.argv.includes('--follow')) {
  const counts = Object.fromEntries(ids.map((id) => [id, readLog(id).length]));
  const once = process.argv.includes('--once');
  setInterval(() => {
    let printed = false;
    for (const id of Object.keys(rooms())) {
      const log = readLog(id);
      for (const m of log.slice(counts[id] ?? 0)) {
        if (m.from !== 'user' && !callsClaude(m)) continue;
        console.log(`[${room(id).name}] ${formatMessage(m).replace(/\n/g, ' ⏎ ')}`);
        printed = true;
      }
      counts[id] = log.length;
    }
    if (once && printed) process.exit(0);
  }, 3000);
} else {
  const parts = [];
  for (const id of ids) {
    const fresh = unseen(id).filter((m) => m.from !== 'claude');
    if (fresh.length) parts.push(`## Room "${room(id).name}" (${id})\n\n${fresh.map(formatMessage).join('\n\n')}`);
    markSeen(id);
  }
  if (parts.length) {
    console.log(
      `New in the rooms since Claude last looked. Reply with room_post (room: the id) if a message is addressed to Claude; ` +
        `the models' views are advice, the Developer decides.\n\n` +
        parts.join('\n\n'),
    );
  }
}

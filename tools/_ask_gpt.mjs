import { post, ask, formatMessage } from './gpt-room/room.mjs';
const [text, ...files] = process.argv.slice(2);
post('main', 'claude', text, { attachments: files });
for (const m of await ask('main', 'gpt')) console.log(formatMessage(m));

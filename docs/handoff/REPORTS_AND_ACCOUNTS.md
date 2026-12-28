# Bug reports (Del key), Sentry and Cloudflare

How to let someone else see players' reports, and how to run the online parts from your own accounts. Rules and prices for Sentry and Cloudflare were checked on 2026-12-28.

**Never put a password, a TURN secret or an API key in the repository.** Hand over access by inviting people, not by sharing a login.

## The Del key
`Del` works anywhere in the game, in every build, unless a text box has the keyboard.

1. It captures the frame and the game's state, pauses a solo sortie, and opens a window to type what happened (`scripts/bug_note.gd`).
2. **SAVE only saves, to the player's own PC.** Reports go in a `bugreports` folder next to the game's .exe, or in `Documents/NeverDieInVain/` if that folder can't be written to. Each has `note.txt`, `screenshot.png`, `state.json` and `log_tail.txt`, plus a zip of them.
3. When the player closes the game, it asks once whether to send the saved reports. They go as one upload (`scripts/bug_quit.gd`, `scripts/bug_send.gd`). Nothing is sent without a yes.
4. After a crash, the next launch's main menu offers SEND REPORT.

Good to know:
- **Only exported builds ask to send.** Running from the editor just saves.
- **With an empty `DSN`, which is how this repository ships, Del still saves but nothing can be sent.** A player can still send you the zip by hand.
- API keys, IP addresses and the Windows user name are removed before anything is written. What the player typed is not checked, so treat reports as private.
- `Shift+Del`, in development runs only, flags the voice line playing at that moment (`scripts/dev_flags.gd`).
- To change the key, edit `_input` in `scripts/bug_note.gd`, then the text that names it in `README.md` and `FAQ.txt`.

## Sentry: who can see the reports
Reports go to the Sentry project whose address (the DSN) was built into that copy of the game. The original project is `ndiv`, in the organization `ndiv`, stored in the EU. Pick one:

### A. Let someone into the existing project
Best if the original author stays involved. Players need no update, and old reports stay visible.

1. An owner or manager opens **Organization Settings > Members** in Sentry and invites them by email.
2. Give them the **Member** role to read and handle reports, or **Manager** to also manage people.

**The free plan allows one user only.** A second person needs the Team plan (from $26 a month). To stay free, use B or C.

### B. Hand the whole project over
Best for a full handover. The new owner first makes a Sentry organization of their own.

1. The original owner opens **Project Settings > General Settings > Transfer Project** and enters the new organization owner's email.
2. The new owner approves it from the email.
3. Send a test report (below). Sentry's page doesn't say whether the old DSN keeps working after a transfer, so check before you rely on it.

### C. Start a new project
Best for a fork, or if the old reports aren't needed. This is the only one that needs a new build.

1. Make a free Sentry account and a project. Choose Godot as the platform.
2. Copy the DSN from the project's **Client Keys (DSN)** settings.
3. Paste it into `const DSN := ""` in `scripts/bug_send.gd`.
4. In the project's security settings, turn on the option that stops IP addresses being stored. The original project has it on, and players are told that no personal information is collected.
5. Export and release. **Copies already downloaded keep sending to the old project** until the player updates.

A DSN can only add reports, never read them, so it's safe inside the game. Leave it in the script, not in `data/`: a mod can replace data files and could redirect players' reports. `tools/public_snapshot.py` empties it in the public copy on purpose, and its own pattern relies on that line staying as it is.

### Test it
- Without touching a real project: `python tools/bug_send_test.py`
- One real report: run the game with `-- --bugnote-test=sendone --bugsend-dsn=<your DSN>`. It should print that the report arrived, and then show up in Sentry.

### Where to look
- **Del reports** are under **Feedback**. Look in its Spam tab too, because real ones can land there.
- **Crashes** are under **Issues**, titled "Crash: <mission>". A new crash can join an issue that is already archived, so look for new events, not only new issues.

## Cloudflare: the server list and relay
One Cloudflare Worker, `ndiv-master`, does three jobs: it lists public games, helps players connect, and tells the game the latest version. It also hands out keys for Cloudflare's TURN relay. The code is in `tools/master_server/`, and its [README](../../tools/master_server/README.md) covers every feature and limit. Solo, LAN and joining by address work without it.

### A. Let someone into the existing account
Players need no update.

1. A Super Administrator opens **Members > Invite members** in the Cloudflare dashboard and enters their email.
2. Give them only what they need, such as access to Workers. Account-wide admin also reaches billing.
3. They run `npx wrangler login` in `tools/master_server`, and can then deploy.

### B. Move it to your own account
1. Make a free Cloudflare account.
2. In `tools/master_server`, run `npx wrangler login`, then `npx wrangler deploy`. It prints your address.
3. Open that address. It should say `NDIV master server`.
4. For the relay, make a TURN key in the dashboard (**Realtime > TURN Server**). Then run `npx wrangler secret put TURN_KEY_ID` and `npx wrangler secret put TURN_KEY_TOKEN`, pasting each value when asked, and deploy again. Without a TURN key everything else still works, but some players behind strict routers can't join.
5. Put your address in `url` in `data/master_server.json`, then export and release.

**Copies already downloaded keep using the old address.** The original owner should leave the old Worker running until most players have updated. Players on the old and new lists can't see each other's public games.

The TURN secrets can't be read back out of Cloudflare, by anyone. A new owner makes their own, and the old owner then deletes the old key.

### Costs
- The Worker's free plan allows about 100,000 requests a day, roughly 20 games listed round the clock. After that the list stops until midnight UTC. Watch `/stats` at the Worker's address.
- The relay gives 1,000 GB a month free, then charges per GB, with no spending cap found. **Set a billing alert.**

### After each release
Once the download is live, set `LATEST` in `tools/master_server/wrangler.toml` and run `npx wrangler deploy`. Older copies then tell players there's an update.

## Handover checklist
- [ ] Sentry: person invited, project transferred, or new DSN set
- [ ] A test report arrived, and the new person can open it
- [ ] Cloudflare: person invited, or new Worker deployed and its address set
- [ ] TURN key made, and a billing alert set
- [ ] A release is out, if a DSN or address changed
- [ ] Old access removed: members, DSN (Sentry, Client Keys) and TURN key, once nobody needs them

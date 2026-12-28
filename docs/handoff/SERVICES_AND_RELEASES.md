# Online services and releases

## Services
Step by step, for handing over Sentry, the Del key reports and Cloudflare: [REPORTS_AND_ACCOUNTS.md](REPORTS_AND_ACCOUNTS.md).

None is needed to play solo, on a LAN, or by typing a host's address.

| Service | What it does | Where | To take it over |
|---|---|---|---|
| Server list | Lists public games, introduces players to hosts, serves the latest version number | `tools/master_server/` (a Cloudflare Worker), address in `data/master_server.json` | Deploy your own by its README, then change the address |
| Relay | Last resort when two players can't connect directly | Cloudflare TURN, keys kept as Worker secrets `TURN_KEY_ID` and `TURN_KEY_TOKEN` | Create your own TURN key |
| Bug and crash reports | Players choose to send a report | Sentry, `DSN` in `scripts/bug_send.gd` | Create a Sentry project and paste its DSN |
| AI chat | Optional conversations with characters | OpenRouter, Ollama or any compatible address | Nothing: each player uses their own key |
| Downloads | Where players get the game | itch.io | Your own page |

- **The public repo has an empty `DSN`,** so reporting is off until you set one. That stops a fork from sending its players' reports to the original project.
- **The server list address still points at the original author's Worker.** Older released versions use it too. If it is switched off, their public list goes empty but direct joining still works.
- **Reports can hold what a player typed.** Treat them as private. The game scrubs keys, IP addresses and the Windows user name before sending.
- Keep the DSN in the script, not in `data/`: a mod can replace data files and could redirect reports.

## Making a release
`tools/export_release.sh` does the whole job: checks, export, tests of the exported game, and the zips. It was written for encrypted builds on the original PC, so it will fail for you until you decide these:

1. **Encryption.** The preset encrypts the pack. With public source there is little reason to. To turn it off, set `encrypt_pck` and `encrypt_directory` to `false` in `export_presets.cfg` and remove the script's checks for them. To keep it, make your own key. The original key isn't included and can't be shared.
2. **The engine.** `custom_template/release` points at a patched Godot 4.7.2. The patches fix crashes players really had: text drawn during loads, memory damage at exit, scripts resuming on the wrong thread, and DirectX 12 faults. They also add the small update pack. The patches and build steps are in [tools/engine/README.md](../../tools/engine/README.md). Godot's own template works for trying things out, but expect those crashes back.
3. **The patch pack.** Updates from 0.8.0 on are a small `NDIV_patch.pck` laid over a fixed base, the 0.7.13 pack. That base file is only on the original PC and inside the 0.7.13 download. For a fresh start, make a new base with `tools/export_release.sh --new-base`.

Then, for each version:
1. Set `config/version` in `project.godot`.
2. Update `CHANGELOG.txt`, and `FAQ.txt` and `README.md` if keys or rules changed.
3. Run `tools/export_release.sh`.
4. Play the exported build in a window. Some faults only happen there.
5. Upload it, then set `LATEST` in `tools/master_server/wrangler.toml` and deploy. Never before the download is live.

## Mods
Mods hold data and assets, never code: players run them without checking. Please keep that rule. `tools/make_modkit.py` builds the kit modders use, and its `NEVER` list names files that must not be handed out.

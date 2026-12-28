# Net and save rules

Read this before you add or change any of these:

- an `@rpc` in `scripts/net.gd`;
- a lounge message kind in `_lounge_msg`;
- anything a guest sends that ends up in a save: pilot records, KIA, claims, the flown list.

These rules come from the security review of 2026-11-16. That review found 9 RPCs any player could abuse. Each was a small addition by a different session, fine on its own, but none checked who was allowed to send it.

`tools/quick_check.sh` enforces rule 1 (through `tools/rpc_lint.py`). The other rules are on you.

## 1. Every `any_peer` RPC says who may send it

Any connected pilot can call an `any_peer` RPC, with any arguments, on any machine. The body must do one of these:

- `_sender_is(slot)`: the sender is that slot's pilot or the host. Use it for per-pilot data such as states, chat or chaff.
- `multiplayer.get_remote_sender_id()`: an explicit check, for example host-only (`== 1`) or taking the slot from the sender instead of from the arguments.
- `# rpc-open: <why>`: anyone may send it, and the comment says why that is harmless. `_shake` qualifies because it can only help.

Host-to-guest traffic should use `@rpc("authority", ...)` where it can. Where a guest relays it (`_lounge_msg`), the guest drops the kinds listed in `HOST_ONLY_LOUNGE` unless the host sent them.

`_fx` carries effects, and some do more than draw (a self-destruct kills, a weapons order is obeyed), so a guest's go through `NetGuard.guest_fx_ok` (`scripts/net_guard.gd`). A new fx kind goes in `FX_HOST` if only the host sends it, or in `FX_OWN` if it is about one machine.

A peer that connected but never sent `_hello` has slot -1. It may send nothing, and the host hangs up on it after `HELLO_WITHIN` seconds.

## 2. Numbers from the wire are untrusted

- **Floats and vectors:** run them through `_finite3` or `is_finite` before they reach the swarm, the C++ native code or physics. A NaN in the C++ code was an out-of-bounds read.
- **Counts:** clamp every count that drives a loop (`clampi(count, 0, 64)`), and `slice` arrays to the same cap.
- **Ranges:** bound radii and damage (`r <= 500`, `dmg >= 0`).

## 3. Strings from the wire never become paths

Mission ids go through `Net.safe_mission_id()`. Never build a `res://` or `user://` path from a guest's string without it. Cap string lengths too: records are capped at 16384 bytes and lines at `AiShare.MAX_LINE`.

This goes for reading files too: on Windows, opening `//someone/share` signs in to that computer and can leak the player's login hash. Looks arrive through `NetGuard.clean_looks`, which drops anything like a path. Never open a file a look names (the `body_file` trial did, until 2026-12-23).

## 4. Guests write only their own records

A guest's KIA, struck and claim records are accepted only for pilot ids that guest announced in hello or hi_back (`_announced`, at most 8 per slot). The host's records are never taken from a guest: `NetGuard.is_protected` refuses its own pilots, its AI roster and the story's. The first guest to name a pilot keeps it. Records are rebuilt from known fields (`clean_record`, `clean_claim`), at most `RECORDS_HOUR` an hour from one address.

## 5. Rate and size limits on anything that costs the host

The AI relay has per-guest caps keyed by address, plus `HOST_PER_HOUR`. Any new host-paid service (HTTP, generation, heavy builds) needs a cap like that before it ships.

The join handshake is read before anyone is let in: `AUTH_MAX_BYTES` (1 KB), or `AUTH_MODS_BYTES` (16 KB) for a message with a list of mods. That list is a stranger's text: `ModsDiff.clean` keeps at most 64 rows of a valid id, a cut and cleaned name and version, and a hex fingerprint. The host's screen never shows a guest's names for its mods.

## 6. Check it

- `tools/mods_diff_test.tscn` (seconds) and `tools/mods_join_test.py` (2 to 3 minutes, headless): mods that don't match, without and with a connection.

- `tools/net_guard_test.gd` (a few seconds): the rules in `NetGuard`. Add a case for a new one.
- `tools/quick_check.sh` (fast, about 1 minute): every script parses and rule 1 holds.
- For a net change, also run `tools/net_test.sh` (about 4 minutes, windowed) or `tools/mp_test.sh -t 30`, and the lobby or AI-share test if you touched those.

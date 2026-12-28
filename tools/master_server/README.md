# NDIV master server

A Cloudflare Worker that lists the games being hosted right now. It is only a list: players still
connect straight to the host, and the JOIN panel still asks each host's status port for pilots,
password and ping. API and limits are at the top of `worker.js`.

**Live since 2026-12-12:** https://ndiv-master.ndivthegame.workers.dev (the Developer's own Cloudflare account, free plan).

## Test (no account needed)

    node tools/master_server/test.mjs

## Deploy (once)

1. Make a free Cloudflare account at dash.cloudflare.com.
2. In this folder, run `npx.cmd wrangler login` (opens the browser to approve).
3. Run `npx.cmd wrangler deploy`. It prints the address, e.g. `https://ndiv-master.<you>.workers.dev`.
4. Open that address: it should say `NDIV master server`.

To update after changing `worker.js`, run `npx.cmd wrangler deploy` again. The list is kept in
storage, so the hosts on it stay listed. Keep the list out of memory alone: Cloudflare puts the object to sleep after
10 seconds without a request and drops it (`test.mjs` stands in for that with `fake_storage.mjs`).

## The latest version (0.8.0 on)

`/version` gives the newest release's number, and the game's main menu says so when the player's is older
(`scripts/update_check.gd`: once a launch, off in SETTINGS > GAMEPLAY > CHECK FOR UPDATES). After an upload is live on itch:

1. Set `LATEST` in `wrangler.toml` to the new version, e.g. `"0.8.1-alpha"`.
2. Run `npx.cmd wrangler deploy` in this folder.

Never before the download is up. The first deploy with `/version` in it can go out any time: older games don't ask.

## Free plan headroom

About 100,000 requests a day, counted from midnight UTC; past it the list stops answering until the next midnight. A game
from 0.7.5 on costs 3 to 4.5 requests a minute while it's listed: an announce a minute (two if the host has IPv6) and a
`/wait` held up to 25 s and sent again at once. A REFRESH costs one, a JOIN two to five. So the free plan covers about
20 games listed round the clock. 2026-12-19 used 31,000 (about 165 game-hours), up some 45% a day since 0.7.7: watch
`/stats` (its `requests`), and move to Workers Paid ($5 a month, 10 million requests) before it gets near.

## Counts (/stats, 2026-12-20)

`/stats` (open it in a browser) shows what the list counted, a UTC day a row: games listed, how many someone joined or
took on a sortie, game- and pilot-minutes, the most at once, versions, knocks and whether the host picked them up, relay
keys, and every request by path. What each means is at the top of `worker.js`. No names or addresses, so it's public.
Stored at most every 30 s, so a restart can lose the last few. Older days: Cloudflare's dashboard (requests only) and
TURN analytics (relay bytes per key) through the Cloudflare connector.

## Hosts with more than one address (0.7.9)

On 2026-12-20 hosts picked up 52 of 57 relay knocks, yet 12 relay joins got nothing from the host at all (TURN bytes
608 in / 252 out: the guest's address on the relay, then silence). The relay only lets in the addresses the guest
permits, and the guest permitted only the one the list saw, over HTTPS. A provider with more than one address can send
the game's UDP from another. So from 0.7.9 the host sends `uip`, the addresses the address-check (STUN) servers saw it
on (checked again every 5 minutes), `/ask` passes them on, and the guest's relay permits them all. `games_more_ips` in
`/stats` counts the hosts this applies to. Old games and old workers ignore the field.

## In the game

- `data/master_server.json`: put the deployed address in `url`. Empty means no public list.
- A custom domain (some providers, e.g. in SE Asia, block or poison `*.workers.dev`): add it to the Worker in the
  Cloudflare dashboard (Workers > the worker > Settings > Domains & Routes > Add > Custom domain; the domain's DNS must
  be on Cloudflare), then list it first in `data/master_server.json` and keep workers.dev second:
  `"urls": ["https://list.example.com", "https://ndiv-master.ndivthegame.workers.dev"]`. The game tries them in order;
  a request that never connects (no connection, DNS, TLS, timeout; an HTTP error reply doesn't count) moves on to the
  next, and the one that answered is used for the rest of the session (log: `MASTER: using <host>`). `url` alone still works.
- HOST SETTINGS > "List this game publicly", off by default.
  While hosting, the game announces every minute, retries 10 s after a failure, and leaves when hosting
  stops. Quitting the game doesn't send a leave, so the entry times out within 2.5 minutes.
- JOIN panel: REFRESH also fetches `/list?proto=<NET_PROTOCOL>&names=1` and adds PUBLIC rows: names, no addresses. The game announces over IPv4 on purpose (hosting.gd `_master_ready`), and a second time over
  IPv6 if the host has it, with the same `sid`, so the JOIN panel shows one row for both.

## Names, not addresses (0.7.7)

The list doesn't give out where a game is. JOIN asks for one game's address (`/ask`, ten a minute per player) at the moment
it's pressed, because players connect straight to the host. Someone set on it can still collect addresses one at a time;
only sending every game through the relay would stop that.

A game can't ping a host it has no address for, so the list sends a guess (`ms`, shown as `~40 ms`), worked out from how far
apart Cloudflare puts the two. Only a place rounded to 5 degrees (some 500 km) is kept, and no place is ever sent. It's off
for anyone on a VPN, and blank when Cloudflare can't say or the host was last heard by an older `worker.js`.

Deploy `worker.js` before 0.7.7 goes out: with the older one the new game still works, but the list still shows addresses.
Games up to 0.7.6 keep working: they ask without `names=1` and get each other's addresses, never a 0.7.7 host's.
So a 0.7.6 host's address is only out of the list once they've updated (and of the bare `/list` page at once).

## Letting friends in without open ports (0.7.5)

`/wait` and `/knock` introduce a guest to a host whose router lets nobody in; how it works is at the top of
`scripts/punch.gd`, the API in `worker.js`. No game traffic goes through Cloudflare. Older versions of the game ignore
it, and this version works with an older `worker.js` (nobody can knock, that's all), so either can go out first.

Cost: a waiting host sends one request every 25 s (3,500 a day) on top of its announces, so the free plan covers
about 20 games hosted round the clock. The held requests keep the Durable Object awake: at most 11,000 GB-s a day.

## The relay (on since 2026-12-15)

For routers no introduction gets through: `scripts/relay.gd` on the guest's side, Cloudflare's TURN service in the
middle. JOIN only uses it after the direct ways have failed. It's on while both secrets below exist.

1. Cloudflare dashboard > Realtime > TURN Server: create a key. Its secret is shown once.
2. In this folder: `npx.cmd wrangler secret put TURN_KEY_ID`, then `npx.cmd wrangler secret put TURN_KEY_TOKEN`. Paste each
   when asked. Never put them in a file here.
3. `npx.cmd wrangler deploy`. `/list` then says `"relay": true`.

To switch it off: `npx.cmd wrangler secret delete TURN_KEY_TOKEN`. That stops new keys; keys already handed out last up to
8 hours unless the TURN key itself is deleted in the dashboard.

Cost (Cloudflare's docs, 2026-12-15): 1,000 GB a month free, then $0.05 per GB sent to the guest. They mention no
spending cap. Our own limits are in `worker.js`: keys only for a listed game, 6 an hour per address, 400 a day. The daily
count is stored, so a restart of the list keeps it; the hourly one is in memory. A key has no limit on data, so it's still
a brake, not a guarantee: set a billing alert in the Cloudflare dashboard as well.

Test: `tools/punch_test.sh` (headless; simulated strict routers in `local.mjs`).

## Testing the game against it locally

    node tools/master_server/local.mjs

Then run the game with `--master=http://127.0.0.1:8787`. The flag also turns on announcing in a test
run, e.g. `--net-test=host:50 --port=7815` in one copy and `--net-test=lan` in another.

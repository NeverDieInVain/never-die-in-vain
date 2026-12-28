// NDIV master server: a Cloudflare Worker that keeps the list of games being hosted right now.
//
// It is only a list. Players still connect straight to the host (UDP 7777), and the JOIN panel still
// asks each host's status port for pilots, password lock and ping, as it does for saved servers.
//
//   POST /announce  {"port": 7777, "name": "SHIRANUI's base", "ver": "0.6.11-alpha", "proto": 104}
//                   -> {"ok": true, "every": 60, "ttl": 150}. Send again every `every` seconds while hosting.
//   POST /leave     {"port": 7777}  -> {"ok": true}. Sent when hosting stops (a crash just times out).
//   GET  /list?proto=107&names=1    -> {"servers": [{"sid", "port", "name", "ver", "proto", "age", "st", "ms"}], "now"}, one row a game
//   POST /ask    {"sid"}            -> {"ok": true, "ip", "ip6", "port", "mport", "uip"}: where one listed game is, when a player presses JOIN
//   GET  /list?proto=106            -> the same list as games up to 0.7.6 read it, with "ip" in each row
//   GET  /                          -> a one-line health check.
//   GET  /version                   -> {"latest": "0.8.0-alpha"}: the newest release (LATEST in wrangler.toml), for the main menu's
//                   update notice (scripts/update_check.gd, 0.8.0 on). Nothing is counted or kept.
//   GET  /stats?days=14             -> {"days": [{"day": "2026-12-20", "games", ...}], "now"}: what the list has counted, a UTC day a row
//
// STATS (the Developer 2026-12-19: "do the changes for counting games directly"): counts, no names, no addresses.
//   games            games that went on the list that day (a session counts once, over IPv4 and IPv6 alike; one that
//                    drops off for 2.5 minutes and comes back counts again)
//   games_joined     of those, the ones a second pilot came into
//   games_sortie     the ones that went out on a sortie
//   pilots_joined    each time a game's pilot count went up (a pilot in and out within a minute is missed)
//   game_minutes     a minute for each game listed; pilot_minutes the same for each pilot in it
//   peak_games       the most games listed at once; peak_pilots the most pilots in them
//   versions         new games by version
//   knocks           guests asking a host to let them in (direct: IPv4 / IPv6, relay), and *_heard: how many of those
//                    the host's game picked up. A relay knock heard that still didn't get through = the host's packets
//                    never reached the relay.
//   relay_keys       relay keys handed out
//   games_more_ips   new games whose address-check servers saw an IPv4 address the list didn't: a provider with more
//                    than one address (0.7.9 on, which sends "uip")
//   requests        every request by path; refused: the ones answered with an error, by path and status
// Kept in memory and stored at most every STATS_SAVE seconds, so a sleep can lose the last few: counts, not a ledger.
//
// ADDRESSES: /list doesn't give them out (the Developer 2026-12-16), so opening it shows names. Players connect straight to
// the host, so one who joins has to be told; /ask does that a game at a time, and ASKS_PER_MIN keeps anyone from
// walking the whole list quickly. It's a curtain, not a wall. Games up to 0.7.6 need the address in the list: they get
// it for each other's, never for a host that announced "hide": true (0.7.7 on; they couldn't join it anyway).
//
// "ms": a game can't ping a host it has no address for, so the list guesses (the Developer 2026-12-17: "ping should probably
// show in the server browser"): from the distance between where Cloudflare puts the two. Both are first rounded to GRID
// degrees, some 500 km, which is all that's kept and so all that asking from many places could ever give away. Left out when
// Cloudflare can't say.
//
// INTRODUCTIONS (scripts/punch.gd): how a guest reaches a host whose router lets nobody in. Both send the first
// packet outwards at the same moment, so each router takes the other's packets for answers. Optional fields on
// /announce: "sid" (public, names this session), "key" (secret, proves the host), "mport" (the port the host's
// router shows the internet), "st" {c, m, ph, pw} (pilots, seats, phase, password yes/no). A host with IPv6
// announces twice, once over each, with the same sid. /list hands out sid and st (mport to the old games), never the key.
//   POST /wait   {"sid", "key"}   the host's: held up to HOLD ms -> {"ok": true, "knocks": [{"ip", "port"}]}
//   POST /knock  {"sid", "port"}  a guest's -> {"ok": true, "waiting": bool}. The address passed on is the one
//                   Cloudflare saw, so a knock can only ever point a host at the guest who sent it.
// "uip" on /announce (0.7.9 on): up to MAX_UIP public IPv4 addresses the address-check (STUN) servers saw the host on.
// Only /ask gives them out, for the guest's relay to let the host in from any of them (a provider with more than one
// address may send the host's game packets from one this list never sees). The relay only ever accepts packets from
// them, so a host naming someone else's machine there gains nothing.
//
// THE RELAY (scripts/relay.gd), for when no direct way opens: Cloudflare's TURN service. Off unless the secrets
// TURN_KEY_ID and TURN_KEY_TOKEN are set. It costs money past a monthly free amount, so keys are only handed out
// for a game that's on the list, they last a few hours, and there's a daily limit.
//   POST /relay  {"sid"}  a guest's -> {"ok": true, "host", "port", "user", "pass"}
//   POST /knock  {"sid", "port", "relay"}  the guest's address on the relay instead of its own; the host is told
//                   the guest's too ("from"). Only a public IPv4 address, and only while the relay is on. The host
//                   sends it 24 four-byte packets, so it's no use for flooding anyone.
// /list and /announce answer "relay": true while it's on.
//
// The host's address is ALWAYS the one Cloudflare saw the request come from (CF-Connecting-IP); an
// address in the body is ignored, so nobody can list someone else's machine. It may be IPv6.
//
// The list is kept in the storage of one Durable Object, with a copy in its memory. Cloudflare puts the object to
// sleep after 10 seconds without a request and drops its memory: kept there alone, a host showed for 10 seconds of
// every minute (fixed 2026-12-13, lost again when the introductions went online 2026-12-15). Knocks and waits are only in
// memory: they don't outlive a wait. The relay's daily count is stored too (2026-12-17: it's what stands between us and a
// bill, and a sleep or a deploy set it back to 0), as times alone: whose keys they were stays in memory.

const EVERY = 60;          // seconds between a host's announces
const TTL = 150;           // a host not heard for this long drops off (two missed heartbeats and a bit)
const MIN_GAP = 10;        // the same host announcing faster than this is told to slow down
const PER_IP = 3;          // hosts one address may list (different ports)
const MAX_HOSTS = 1000;    // the whole list
const MAX_BODY = 1024;     // bytes
const NAME_LEN = 32;
const VER_LEN = 24;
const HOLD = 25000;        // ms a /wait is held open with nobody knocking
const KNOCK_KEEP = 10;     // seconds a knock waits for the host's next /wait
const KNOCKS_PER_MIN = 15; // from one address
const KNOCKS_PER_HOST = 40;// to one host, a minute
const ASKS_PER_MIN = 10;   // addresses told to one address
const RELAY_TTL = 8 * 3600; // seconds a relay key works: longer than anyone plays in one go
const RELAYS_PER_DAY = 400;// keys a day, everyone together
const RELAYS_PER_IP = 6;   // keys an hour, one address
const RELAYS = "relays";   // the stored times of the last day's keys (every other row is a host, "ip|port", or STATS)
const STATS = "stats|";    // a day's counts, "stats|2026-12-20"
const STATS_SAVE = 30;     // seconds: the counts are stored at most this often
const STATS_DAYS = 120;    // days of counts kept
const MAX_VERS = 30;       // versions counted in a day; the rest go under "other"
const MAX_UIP = 4;         // addresses a host may name in "uip"
const GRID = 5;            // degrees: how roughly a place is kept
const SID = /^[0-9a-f]{16,32}$/;
const KEY = /^[0-9a-f]{32,64}$/;

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: {"content-type": "application/json", "cache-control": "no-store"},
  });
}

// Printable text only, trimmed and cut to `len`.
function clean(s, len) {
  if (typeof s !== "string") return "";
  return s.replace(/[\u0000-\u001f\u007f-\u009f​-‏‪-‮⁦-⁩]/g, "").trim().slice(0, len);
}

function validPort(p) {
  return Number.isInteger(p) && p >= 1024 && p <= 65535;
}

// An IPv4 address out on the internet.
function publicIp(ip) {
  const o = typeof ip === "string" && /^\d{1,3}(\.\d{1,3}){3}$/.test(ip) ? ip.split(".").map(Number) : null;
  if (!o || o.some((x) => x > 255)) return false;
  const [a, b] = o;
  return !(a === 0 || a === 10 || a === 127 || a >= 224 || (a === 100 && b >= 64 && b < 128) || (a === 169 && b === 254)
    || (a === 172 && b >= 16 && b < 32) || (a === 192 && b === 168));
}

// The host's addresses as address-check servers saw them ("uip"): public IPv4 only, each once, MAX_UIP at most.
function addresses(list) {
  return Array.isArray(list) ? [...new Set(list.filter(publicIp))].slice(0, MAX_UIP) : [];
}

// The host's own status, checked field by field; null if it isn't one.
function status(st) {
  if (!st || typeof st !== "object") return null;
  const n = (v) => (Number.isInteger(v) ? Math.min(99, Math.max(0, v)) : 0);
  const out = {c: n(st.c), m: Math.max(1, n(st.m)), ph: st.ph === "sortie" ? "sortie" : "lounge", pw: st.pw === true};
  // From 0.7.8: the host's CAUSALITY GLITCH (0-3) and a short hash of their gun and shield mods ("" = none).
  if (Number.isInteger(st.cg) && st.cg >= 0 && st.cg <= 3) out.cg = st.cg;
  if (typeof st.eq === "string" && /^[0-9a-f]{0,16}$/.test(st.eq)) out.eq = st.eq;
  // From 0.7.9: the host's VIEW IN MULTIPLAYER (0 any, 1 first person only, 2 third person only).
  if (Number.isInteger(st.vw) && st.vw >= 0 && st.vw <= 2) out.vw = st.vw;
  // From 0.7.12: on a sortie that a player can still join.
  if (st.jo === 1) out.jo = 1;
  return out;
}

// Where Cloudflare puts a caller, to the nearest GRID degrees: "50,-5", or "".
function place(cf) {
  const v = [cf && cf.latitude, cf && cf.longitude].map((x) => (x === undefined || x === null || x === "" ? NaN : Number(x)));
  return v.every(Number.isFinite) ? v.map((x) => Math.round(x / GRID) * GRID).join(",") : "";
}

// A likely ping between two places, to the nearest 10 ms; 0 = no idea. Light in fibre does 100 km there and back in 1 ms,
// cables take the long way round (x 1.6), and the two homes' own lines add some 15.
function guess(a, b) {
  if (!a || !b) return 0;
  const [la, lo, lb, mo] = `${a},${b}`.split(",").map((x) => (Number(x) * Math.PI) / 180);
  const c = Math.sin(la) * Math.sin(lb) + Math.cos(la) * Math.cos(lb) * Math.cos(lo - mo);
  const km = 6371 * Math.acos(Math.min(1, Math.max(-1, c)));
  return Math.round((15 + km * 0.016) / 10) * 10;
}

// A day's counts, empty. (seen: 0 so a worker from before STATS, after a rollback, drops the row as a host long gone.)
function freshDay(day) {
  return {seen: 0, day, games: 0, games_joined: 0, games_sortie: 0, pilots_joined: 0, game_minutes: 0, pilot_minutes: 0,
    peak_games: 0, peak_pilots: 0, versions: {}, knocks: {direct: 0, direct_heard: 0, relay: 0, relay_heard: 0}, relay_keys: 0,
    games_more_ips: 0, requests: {}, refused: {}};
}

async function readBody(request) {
  const text = await request.text();
  if (text.length > MAX_BODY) return null;
  try {
    const d = JSON.parse(text);
    return d && typeof d === "object" && !Array.isArray(d) ? d : null;
  } catch {
    return null;
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/") {
      return new Response("NDIV master server\n", {headers: {"content-type": "text/plain"}});
    }
    if (request.method === "GET" && url.pathname === "/version") {
      const v = clean(env.LATEST || "", VER_LEN);
      return json({latest: /^\d+\.\d+(\.\d+)?(-[A-Za-z0-9.]+)?$/.test(v) ? v : ""});
    }
    const known = ["/announce", "/leave", "/list", "/ask", "/wait", "/knock", "/relay", "/stats"];
    if (!known.includes(url.pathname)) return json({ok: false, error: "not_found"}, 404);
    const stub = env.REGISTRY.get(env.REGISTRY.idFromName("main"));
    // The object gets the caller's address in a header we set here; a caller can't forge it, because
    // this request to the object is made by the Worker, not by the caller.
    const headers = new Headers({"x-ndiv-ip": request.headers.get("cf-connecting-ip") || "", "x-ndiv-at": place(request.cf)});
    const body = request.method === "POST" ? await request.text() : undefined;
    return stub.fetch(new Request(request.url, {method: request.method, headers, body}));
  },
};

export class Registry {
  constructor(state, env) {
    this.hosts = new Map();     // "ip|port" -> {ip, port, name, ver, proto, first, seen, sid, mport, st, hide, at}
    this.sessions = new Map();  // sid -> {key, wake, knocks: [{ip, port, at}], times: []}
    this.knockers = new Map();  // ip -> [times]
    this.askers = new Map();    // ip -> [times]
    this.hold = HOLD;
    this.relays = [];           // [{ip, at}] of the last day (ip "" = handed out before a sleep)
    this.env = env || {};
    this.storage = (state && state.storage) || null;
    this.loaded = null;
    this.days = new Map();      // "2026-12-20" -> that day's counts (STATS)
    this.dirtyDays = new Set(); // days counted since they were last stored
    this.dropDays = [];         // days past STATS_DAYS, still to delete from storage
    this.saved = 0;             // when the counts were last stored
    this.counted = new Map();   // a game (its sid, or "ip|port") -> when a minute of it was last counted
  }

  // After a sleep: the hosts back from storage, and the sessions their rows name.
  load() {
    if (!this.loaded) this.loaded = (async () => {
      if (!this.storage) return;
      for (const [k, row] of await this.storage.list()) {
        if (k.startsWith(STATS)) {
          this.days.set(row.day, Object.assign(freshDay(row.day), row));  // (a count added since starts at 0)
          continue;
        }
        if (k === RELAYS) {
          this.relays = row.times.map((at) => ({ip: "", at}));
          continue;
        }
        const {skey, ...h} = row;
        this.hosts.set(k, h);
        if (h.sid && skey && !this.sessions.has(h.sid)) this.sessions.set(h.sid, {key: skey, wake: null, knocks: [], times: []});
      }
    })();
    return this.loaded;
  }

  // Nobody has to ask for the list for the quiet ones to go. Runs again while there are hosts.
  async alarm() {
    await this.load();
    const now = this.now();
    await this.prune(now);
    await this.saveStats(now, true);
    if (this.hosts.size) await this.storage.setAlarm((now + TTL) * 1000);
  }

  // --- the counts (STATS) ---

  // Today's counts (UTC), marked to be stored; a new row at midnight, and the oldest past STATS_DAYS go.
  today(now) {
    const day = new Date(now * 1000).toISOString().slice(0, 10);
    let d = this.days.get(day);
    if (!d) {
      d = freshDay(day);
      this.days.set(day, d);
      for (const old of [...this.days.keys()].sort().slice(0, -STATS_DAYS)) {
        this.days.delete(old);
        this.dirtyDays.delete(old);
        this.dropDays.push(old);
      }
    }
    this.dirtyDays.add(day);
    return d;
  }

  async saveStats(now, force = false) {
    if (!this.storage || (!this.dirtyDays.size && !this.dropDays.length) || (!force && now - this.saved < STATS_SAVE)) return;
    this.saved = now;
    const days = [...this.dirtyDays];
    this.dirtyDays.clear();
    for (const day of days) if (this.days.has(day)) await this.storage.put(STATS + day, this.days.get(day));
    for (const day of this.dropDays.splice(0)) await this.storage.delete(STATS + day);
  }

  tally(now, path, code) {
    const d = this.today(now);
    d.requests[path] = (d.requests[path] || 0) + 1;
    if (code !== 200) d.refused[path + " " + code] = (d.refused[path + " " + code] || 0) + 1;
  }

  // A heartbeat in the counts: `row` is the game's listing as it now stands (already in this.hosts), `mates` its listings
  // as they were before it (none: a new game).
  countAnnounce(now, key, row, mates) {
    const d = this.today(now);
    const c = row.st ? row.st.c : 1;
    if (!mates.length) {
      d.games++;
      const v = row.ver in d.versions || Object.keys(d.versions).length < MAX_VERS ? row.ver : "other";
      d.versions[v] = (d.versions[v] || 0) + 1;
    }
    const before = mates.length ? Math.max(...mates.map((h) => (h.st ? h.st.c : 1))) : 1;  // (the host alone, when it's new)
    if (c > before) d.pilots_joined += c - before;
    if (row.j && !mates.some((h) => h.j)) d.games_joined++;
    if (row.s && !mates.some((h) => h.s)) d.games_sortie++;
    if (row.m && !mates.some((h) => h.m)) d.games_more_ips++;
    const game = row.sid || key;
    if (now - (this.counted.get(game) || 0) >= 50) {  // (once a minute however many addresses it announces over)
      this.counted.set(game, now);
      d.game_minutes++;
      d.pilot_minutes += c;
    }
    const games = new Map();
    for (const [k, h] of this.hosts) if (!games.has(h.sid || k)) games.set(h.sid || k, h.st ? h.st.c : 1);
    d.peak_games = Math.max(d.peak_games, games.size);
    d.peak_pilots = Math.max(d.peak_pilots, [...games.values()].reduce((a, b) => a + b, 0));
  }

  now() {
    return Date.now() / 1000;
  }

  async prune(now) {
    const gone = [...this.hosts].filter(([, h]) => now - h.seen > TTL).map(([k]) => k);
    for (const k of gone) this.hosts.delete(k);
    this.dropSessions();
    for (const who of [this.knockers, this.askers]) for (const [ip, t] of who) if (now - t[t.length - 1] > 60) who.delete(ip);
    for (const [game, t] of this.counted) if (now - t > 2 * TTL) this.counted.delete(game);
    if (this.storage) for (const k of gone) await this.storage.delete(k);
  }

  relayOn() {
    return !!(this.env.TURN_KEY_ID && this.env.TURN_KEY_TOKEN);
  }

  async relay(d, ip, now) {
    if (!this.relayOn()) return json({ok: false, error: "no_relay"}, 503);
    if (typeof d.sid !== "string" || !this.sessions.has(d.sid)) return json({ok: false, error: "no_session"}, 404);
    this.relays = this.relays.filter((r) => now - r.at < 86400);
    const mine = this.relays.filter((r) => r.ip === ip && now - r.at < 3600).length;
    if (mine >= RELAYS_PER_IP || this.relays.length >= RELAYS_PER_DAY) return json({ok: false, error: "relay_limit"}, 429);
    this.relays.push({ip, at: now});
    if (this.storage) await this.storage.put(RELAYS, {seen: 0, times: this.relays.map((r) => r.at)});  // (before the key goes out; seen: 0 so
    // a worker from before this, after a rollback, drops the row as a host long gone)
    const api = this.env.TURN_API || "https://rtc.live.cloudflare.com";
    let s = null;
    try {
      const r = await fetch(`${api}/v1/turn/keys/${this.env.TURN_KEY_ID}/credentials/generate-ice-servers`, {
        method: "POST",
        headers: {authorization: "Bearer " + this.env.TURN_KEY_TOKEN, "content-type": "application/json"},
        body: JSON.stringify({ttl: RELAY_TTL}),
      });
      if (r.ok) s = ((await r.json()).iceServers || []).find((x) => x.username);
    } catch {}
    const m = s && [].concat(s.urls).map((u) => /^turn:([^:?]+):(\d+)\?transport=udp$/.exec(u)).find(Boolean);
    if (!m) return json({ok: false, error: "relay_failed"}, 502);
    this.today(now).relay_keys++;
    return json({ok: true, host: m[1], port: Number(m[2]), user: s.username, pass: s.credential});
  }

  // A session lasts as long as a listing that names it.
  dropSessions() {
    const live = new Set();
    for (const h of this.hosts.values()) if (h.sid) live.add(h.sid);
    for (const [sid, s] of this.sessions) {
      if (live.has(sid)) continue;
      this.sessions.delete(sid);
      if (s.wake) s.wake();
    }
  }

  async wait(d) {
    const s = typeof d.sid === "string" ? this.sessions.get(d.sid) : null;
    if (!s || s.key !== d.key) return json({ok: false, error: "no_session"}, 403);
    if (s.wake) s.wake();  // (a newer wait replaces an older one: the host's connection dropped)
    if (!s.knocks.length) {
      let timer, wake;
      await new Promise((done) => {
        wake = done;
        s.wake = done;
        timer = setTimeout(done, this.hold);
      });
      clearTimeout(timer);
      if (s.wake !== wake) return json({ok: true, knocks: []});
    }
    s.wake = null;
    const now = this.now();
    const knocks = s.knocks.filter((k) => now - k.at <= KNOCK_KEEP).map(({at, ...k}) => k);
    s.knocks = [];
    if (knocks.length) {
      const day = this.today(now);
      for (const k of knocks) day.knocks[k.from ? "relay_heard" : "direct_heard"]++;
    }
    return json({ok: true, knocks});
  }

  // Where one listed game is: both its addresses, if it announced over both, and the others address-check servers saw.
  ask(d, ip, now) {
    const rows = typeof d.sid === "string" && d.sid ? [...this.hosts.values()].filter((h) => h.sid === d.sid) : [];
    if (!rows.length) return json({ok: false, error: "no_session"}, 404);
    const mine = (this.askers.get(ip) || []).filter((t) => now - t < 60);
    if (mine.length >= ASKS_PER_MIN) return json({ok: false, error: "too_soon"}, 429);
    mine.push(now);
    this.askers.set(ip, mine);
    const four = rows.find((h) => !h.ip.includes(":")), six = rows.find((h) => h.ip.includes(":"));
    const uip = addresses(rows.flatMap((h) => h.uip || []).filter((x) => !four || x !== four.ip));
    return json({ok: true, ip: four ? four.ip : "", ip6: six ? six.ip : "", port: (four || six).port, mport: four ? four.mport : 0, uip});
  }

  knock(d, ip, now) {
    const s = typeof d.sid === "string" ? this.sessions.get(d.sid) : null;
    if (!s) return json({ok: false, error: "no_session"}, 404);
    if (!validPort(d.port)) return json({ok: false, error: "bad_port"}, 400);
    if (d.relay !== undefined && !(this.relayOn() && (publicIp(d.relay) || this.env.TURN_API))) return json({ok: false, error: "bad_relay"}, 400);
    const mine = (this.knockers.get(ip) || []).filter((t) => now - t < 60);
    s.times = s.times.filter((t) => now - t < 60);
    if (mine.length >= KNOCKS_PER_MIN || s.times.length >= KNOCKS_PER_HOST) return json({ok: false, error: "too_soon"}, 429);
    mine.push(now);
    this.knockers.set(ip, mine);
    s.times.push(now);
    s.knocks.push(d.relay !== undefined ? {ip: d.relay, port: d.port, from: ip, at: now} : {ip, port: d.port, at: now});
    this.today(now).knocks[d.relay !== undefined ? "relay" : "direct"]++;
    const waiting = !!s.wake;
    if (s.wake) s.wake();
    return json({ok: true, waiting});
  }

  // Every request, counted by path and answer (STATS), and the counts stored when they're due.
  async fetch(request) {
    const res = await this.route(request);
    const path = new URL(request.url).pathname;
    const now = this.now();
    if (path !== "/stats") this.tally(now, path, res.status);
    await this.saveStats(now);
    return res;
  }

  async route(request) {
    const url = new URL(request.url);
    const ip = request.headers.get("x-ndiv-ip") || "";
    const at = request.headers.get("x-ndiv-at") || "";
    await this.load();
    const now = this.now();
    await this.prune(now);

    if (url.pathname === "/stats") {
      if (request.method !== "GET") return json({ok: false, error: "method"}, 405);
      const n = Math.min(STATS_DAYS, Math.max(1, parseInt(url.searchParams.get("days"), 10) || 14));
      const days = [...this.days.values()].sort((a, b) => b.day.localeCompare(a.day)).slice(0, n).map(({seen, ...d}) => d);
      return json({days, now: Math.round(now)});
    }

    if (url.pathname === "/list") {
      if (request.method !== "GET") return json({ok: false, error: "method"}, 405);
      const want = url.searchParams.has("proto") ? parseInt(url.searchParams.get("proto"), 10) : null;
      const names = want === null || url.searchParams.get("names") === "1";  // (every game sends proto: without it, it's a browser)
      const servers = [];
      const shown = new Set();
      for (const h of this.hosts.values()) {
        if (want !== null && h.proto !== want) continue;
        if (names ? shown.has(h.sid) : h.hide) continue;
        if (h.sid) shown.add(h.sid);
        const row = {port: h.port, name: h.name, ver: h.ver, proto: h.proto, age: Math.round(now - h.first)};
        if (!names) row.ip = h.ip;
        const ms = names ? guess(h.at, at) : 0;
        if (ms) row.ms = ms;
        if (h.sid) Object.assign(row, {sid: h.sid, st: h.st}, names ? {} : {mport: h.mport});
        servers.push(row);
      }
      servers.sort((a, b) => a.name.localeCompare(b.name));
      return json({servers, now: Math.round(now), relay: this.relayOn()});
    }

    if (request.method !== "POST") return json({ok: false, error: "method"}, 405);
    if (!ip) return json({ok: false, error: "no_address"}, 400);
    const d = await readBody(request);
    if (!d) return json({ok: false, error: "bad_body"}, 400);
    if (url.pathname === "/ask") return this.ask(d, ip, now);
    if (url.pathname === "/wait") return this.wait(d);
    if (url.pathname === "/knock") return this.knock(d, ip, now);
    if (url.pathname === "/relay") return this.relay(d, ip, now);
    const port = d.port;
    if (typeof port !== "number" || !Number.isInteger(port) || port < 1024 || port > 65535) return json({ok: false, error: "bad_port"}, 400);
    const key = ip + "|" + port;

    if (url.pathname === "/leave") {
      this.hosts.delete(key);
      this.dropSessions();
      if (this.storage) await this.storage.delete(key);
      return json({ok: true});
    }

    // /announce
    const name = clean(d.name, NAME_LEN);
    const ver = clean(d.ver, VER_LEN);
    const proto = typeof d.proto === "number" ? d.proto : NaN;
    if (!name) return json({ok: false, error: "bad_name"}, 400);
    if (!ver) return json({ok: false, error: "bad_ver"}, 400);
    if (!Number.isInteger(proto) || proto < 0 || proto > 1000000) return json({ok: false, error: "bad_proto"}, 400);

    const old = this.hosts.get(key);
    if (old && now - old.seen < MIN_GAP) return json({ok: false, error: "too_soon", every: EVERY}, 429);
    if (!old) {
      let mine = 0;
      for (const h of this.hosts.values()) if (h.ip === ip) mine++;
      if (mine >= PER_IP) return json({ok: false, error: "too_many_from_address"}, 429);
      if (this.hosts.size >= MAX_HOSTS) return json({ok: false, error: "list_full"}, 503);
    }
    // The introductions are extra: without a good sid + key the game is listed as before.
    let sid = "";
    if (typeof d.sid === "string" && SID.test(d.sid) && typeof d.key === "string" && KEY.test(d.key)) {
      const s = this.sessions.get(d.sid);
      if (!s) this.sessions.set(d.sid, {key: d.key, wake: null, knocks: [], times: []});
      if (!s || s.key === d.key) sid = d.sid;
    }
    // The game's listings so far (both addresses of a session; none = a new game), and whether it has had a second pilot
    // (j), been out on a sortie (s) or shown an address the list didn't see (m): kept in the row, so a sleep doesn't count
    // them again.
    const mates = [...this.hosts].filter(([k, h]) => (sid ? h.sid === sid : k === key)).map(([, h]) => h);
    const st = status(d.st);
    const uip = addresses(d.uip);
    const row = {ip, port, name, ver, proto, first: old ? old.first : now, seen: now,
      sid, mport: validPort(d.mport) ? d.mport : 0, st, hide: d.hide === true, at, uip,
      j: mates.some((h) => h.j) || (!!st && st.c >= 2), s: mates.some((h) => h.s) || (!!st && st.ph === "sortie"),
      m: mates.some((h) => h.m) || (!ip.includes(":") && uip.some((x) => x !== ip))};
    this.hosts.set(key, row);
    this.dropSessions();
    this.countAnnounce(now, key, row, mates);
    if (this.storage) {
      await this.storage.put(key, {...row, skey: sid ? d.key : ""});
      if ((await this.storage.getAlarm()) === null) await this.storage.setAlarm((now + TTL) * 1000);
    }
    return json({ok: true, every: EVERY, ttl: TTL, ip, intro: sid !== "", relay: this.relayOn()});
  }
}

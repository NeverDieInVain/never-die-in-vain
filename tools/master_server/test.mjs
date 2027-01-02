// Offline test of worker.js: `node tools/master_server/test.mjs`. No Cloudflare account needed.
// The Durable Object binding is faked with one in-process Registry; the clock is moved by hand.
import worker, {Registry} from "./worker.js";
import {FakeStorage} from "./fake_storage.mjs";

const storage = new FakeStorage();
let clock = 1000;
let reg;
// Cloudflare drops the object's memory after 10 quiet seconds and makes a new one on the next request: so does this.
function wake() {
  reg = new Registry({storage}, {});
  reg.now = () => clock;
}
wake();
const env = {REGISTRY: {idFromName: () => "main", get: () => ({fetch: (req) => reg.fetch(req)})}};

let fails = 0;
function check(what, ok) {
  console.log((ok ? "PASS " : "FAIL ") + what);
  if (!ok) fails++;
}

async function call(method, path, body, ip = "203.0.113.5", cf = undefined) {
  const init = {method, headers: {"cf-connecting-ip": ip, "x-ndiv-ip": "6.6.6.6", "x-ndiv-at": "1,1"}};
  if (body !== undefined) init.body = typeof body === "string" ? body : JSON.stringify(body);
  const req = new Request("https://m.example" + path, init);
  Object.defineProperty(req, "cf", {value: cf});
  const res = await worker.fetch(req, env);
  const text = await res.text();
  let data = null;
  try { data = JSON.parse(text); } catch {}
  return {status: res.status, data, text};
}

const host = {port: 7777, name: "SHIRANUI's base", ver: "0.6.11-alpha", proto: 104};

let r = await call("GET", "/");
check("health", r.status === 200 && r.text.includes("NDIV"));

r = await call("POST", "/announce", host);
check("announce", r.status === 200 && r.data.ok && r.data.every === 60);

r = await call("GET", "/list?proto=104");
check("listed once, real address (forged x-ndiv-ip ignored)", r.data.servers.length === 1 && r.data.servers[0].ip === "203.0.113.5");

r = await call("POST", "/announce", {...host, ip: "1.2.3.4"});
check("too soon is refused", r.status === 429 && r.data.error === "too_soon");

clock += 60;
r = await call("POST", "/announce", host);
check("heartbeat accepted", r.status === 200);
r = await call("GET", "/list?proto=104");
check("heartbeat keeps one entry, age counts from first", r.data.servers.length === 1 && r.data.servers[0].age === 60);

r = await call("GET", "/list?proto=103");
check("other protocol filtered out", r.data.servers.length === 0);
r = await call("GET", "/list?proto=104");
check("same protocol kept", r.data.servers.length === 1);

r = await call("POST", "/announce", {...host, name: "\u0000‮  evil​ name that is far too long to fit in thirty-two  "});
clock += 11;
r = await call("POST", "/announce", {...host, port: 7800, name: "\u0000‮  evil​ name that is far too long to fit in thirty-two  "});
r = await call("GET", "/list?proto=104");
const evil = r.data.servers.find((s) => s.port === 7800);
check("name cleaned and cut", evil && evil.name === "evil name that is far too long t" && evil.name.length <= 32);

r = await call("POST", "/announce", {...host, port: 7900});
check("third host from one address ok", r.status === 200);
r = await call("POST", "/announce", {...host, port: 8000});
check("fourth host from one address refused", r.status === 429 && r.data.error === "too_many_from_address");

for (const [what, body] of [
  ["port below 1024", {...host, port: 80}],
  ["port not a number", {...host, port: "7777"}],
  ["empty name", {...host, port: 7001, name: "   "}],
  ["missing ver", {port: 7002, name: "x", proto: 104}],
  ["bad proto", {...host, port: 7003, proto: -1}],
  ["not json", "{nope"],
  ["array body", "[1,2]"],
  ["oversized body", JSON.stringify({...host, name: "x".repeat(2000)})],
]) {
  r = await call("POST", "/announce", body, "198.51.100.9");
  check("rejects " + what, r.status === 400);
}

r = await call("POST", "/leave", {port: 7777});
r = await call("GET", "/list?proto=104");
check("leave removes it", !r.data.servers.some((s) => s.port === 7777));

r = await call("POST", "/leave", {port: 7800}, "198.51.100.9");
r = await call("GET", "/list?proto=104");
check("another address can't remove it", r.data.servers.some((s) => s.port === 7800));

clock += 151;
r = await call("GET", "/list?proto=104");
check("silent hosts time out", r.data.servers.length === 0);

// --- introductions ---
const sid = "ab".repeat(8), key = "cd".repeat(16);
const intro = {...host, sid, key, mport: 40123, st: {c: 2, m: 4, ph: "lounge", pw: true, junk: "x"}};
reg.hold = 60;
r = await call("POST", "/announce", intro, "203.0.113.20");
check("announce with a session: introduced, told its address", r.data.ok && r.data.intro === true && r.data.ip === "203.0.113.20");
r = await call("POST", "/announce", intro, "2001:db8::20");
check("the same session over IPv6", r.data.ok && r.data.intro === true);
r = await call("GET", "/list?proto=104");
check("both listed with sid, mport and status", r.data.servers.length === 2 && r.data.servers.every((s) => s.sid === sid && s.mport === 40123
  && s.st.c === 2 && s.st.pw === true && !("junk" in s.st)));
check("the key is never handed out", !r.text.includes(key));
check("an older game's status has no glitch or mods", r.data.servers.every((s) => !("cg" in s.st) && !("eq" in s.st)));
clock += 11;
await call("POST", "/announce", {...intro, st: {...intro.st, cg: 2, eq: "0123abcdef"}}, "203.0.113.20");
r = await call("GET", "/list?proto=104");
check("the causality glitch and the mods' hash are passed on", r.data.servers.some((s) => s.st.cg === 2 && s.st.eq === "0123abcdef"));
clock += 11;
await call("POST", "/announce", {...intro, st: {...intro.st, cg: 9, eq: "<b>not a hash"}}, "203.0.113.20");
r = await call("GET", "/list?proto=104");
check("... and nothing else in their place", r.data.servers.every((s) => !("cg" in s.st) && !("eq" in s.st)));
clock += 11;
await call("POST", "/announce", intro, "203.0.113.20");
r = await call("POST", "/announce", {...intro, key: "ee".repeat(16)}, "203.0.113.66");
check("another key can't take the session", r.data.ok && r.data.intro === false);
await call("POST", "/leave", {port: 7777}, "203.0.113.66");
r = await call("POST", "/wait", {sid, key: "ee".repeat(16)}, "203.0.113.66");
check("another key can't wait on it", r.status === 403);
r = await call("POST", "/wait", {sid, key}, "203.0.113.20");
check("a quiet wait ends empty", r.data.ok && r.data.knocks.length === 0);
let w = call("POST", "/wait", {sid, key}, "203.0.113.20");
await new Promise((d) => setTimeout(d, 10));
r = await call("POST", "/knock", {sid, port: 50001, ip: "1.2.3.4"}, "198.51.100.30");
check("a knock says the host is waiting", r.data.ok && r.data.waiting === true);
r = await w;
check("the host gets the guest's real address", JSON.stringify(r.data.knocks) === '[{"ip":"198.51.100.30","port":50001}]');
r = await call("POST", "/knock", {sid, port: 50002}, "198.51.100.30");
check("a knock between waits is kept", r.data.ok && r.data.waiting === false);
r = await call("POST", "/wait", {sid, key}, "203.0.113.20");
check("... and handed to the next wait, once", r.data.knocks.length === 1 && r.data.knocks[0].port === 50002);
r = await call("POST", "/knock", {sid, port: 80}, "198.51.100.30");
check("a knock's port is checked", r.status === 400);
r = await call("POST", "/knock", {sid: "ff".repeat(8), port: 50001}, "198.51.100.30");
check("no such session", r.status === 404);
for (let i = 0; i < 13; i++) await call("POST", "/knock", {sid, port: 50001}, "198.51.100.30");
r = await call("POST", "/knock", {sid, port: 50001}, "198.51.100.30");
check("too many knocks from one address", r.status === 429);
const w1 = call("POST", "/wait", {sid, key}, "203.0.113.20");
await w1;
const w2 = call("POST", "/wait", {sid, key}, "203.0.113.20");
await new Promise((d) => setTimeout(d, 5));
const w3 = call("POST", "/wait", {sid, key}, "203.0.113.20");
await new Promise((d) => setTimeout(d, 5));
await call("POST", "/knock", {sid, port: 50009}, "198.51.100.31");
const [a2, a3] = [await w2, await w3];
check("a newer wait replaces the older", a2.data.knocks.length === 0 && a3.data.knocks.length === 1);

// the relay
r = await call("POST", "/relay", {sid}, "198.51.100.40");
check("no relay unless it's set up", r.status === 503);
r = await call("POST", "/knock", {sid, port: 50001, relay: "198.51.100.200"}, "198.51.100.40");
check("... nor a knock from one", r.status === 400);
let asked = null;
reg.env = {TURN_KEY_ID: "kid", TURN_KEY_TOKEN: "secret-token"};
globalThis.fetch = async (u, init) => {
  asked = {u, auth: init.headers.authorization, ttl: JSON.parse(init.body).ttl};
  return new Response(JSON.stringify({iceServers: [{urls: ["stun:stun.cloudflare.com:3478"]}, {urls: ["turns:turn.cloudflare.com:5349?transport=tcp",
    "turn:turn.cloudflare.com:3478?transport=udp"], username: "u1", credential: "c1"}]}), {status: 201});
};
r = await call("GET", "/list?proto=104");
check("the list says there's a relay", r.data.relay === true);
r = await call("POST", "/relay", {sid}, "198.51.100.40");
check("a guest gets its own keys", r.data.ok && r.data.host === "turn.cloudflare.com" && r.data.port === 3478 && r.data.user === "u1" && r.data.pass === "c1");
check("asked for with our key, for 8 hours", asked.u.includes("/keys/kid/") && asked.auth === "Bearer secret-token" && asked.ttl === 28800);
check("our key is never handed out", !r.text.includes("secret-token") && !r.text.includes("kid"));
r = await call("POST", "/relay", {sid: "ff".repeat(8)}, "198.51.100.40");
check("no keys without a listed game", r.status === 404);
for (let i = 0; i < 5; i++) await call("POST", "/relay", {sid}, "198.51.100.40");
r = await call("POST", "/relay", {sid}, "198.51.100.40");
check("six keys an hour for one address", r.status === 429);
for (let i = 0; i < 810; i++) r = await call("POST", "/relay", {sid}, `198.18.${i >> 8}.${i & 255}`);
check("a daily limit for everyone", r.status === 429 && reg.relays.length === 800);
await call("POST", "/wait", {sid, key}, "203.0.113.20");
r = await call("POST", "/knock", {sid, port: 50005, relay: "198.51.100.200"}, "198.51.100.41");
r = await call("POST", "/wait", {sid, key}, "203.0.113.20");
check("a relay knock names the relay and the guest", JSON.stringify(r.data.knocks) === '[{"ip":"198.51.100.200","port":50005,"from":"198.51.100.41"}]');
for (const bad of ["192.168.1.1", "127.0.0.1", "10.0.0.1", "100.70.0.1", "224.0.0.1", "999.1.1.1", "example.com", 5, null]) {
  r = await call("POST", "/knock", {sid, port: 50005, relay: bad}, "198.51.100." + (42 + String(bad).length));
  check("relay address refused: " + bad, r.status === 400);
}
reg.env = {};

await call("POST", "/leave", {port: 7777}, "203.0.113.20");
r = await call("POST", "/knock", {sid, port: 50001}, "198.51.100.32");
check("the session lives while one listing is left", r.status === 200);
await call("POST", "/leave", {port: 7777}, "2001:db8::20");
r = await call("POST", "/knock", {sid, port: 50001}, "198.51.100.32");
check("... and ends with the last", r.status === 404);

// --- names, not addresses ---
clock += 1000;
const quiet = {...intro, proto: 107, hide: true};
await call("POST", "/announce", quiet, "203.0.113.20");
await call("POST", "/announce", {...quiet, mport: 7777}, "2001:db8::20");
await call("POST", "/announce", host, "203.0.113.21");
r = await call("GET", "/list?proto=107&names=1");
check("by name: one row for both addresses, with its status", r.data.servers.length === 1 && r.data.servers[0].sid === sid && r.data.servers[0].st.c === 2);
check("... and no address or router port in it", !/203\.0\.113|2001:db8|"ip"|mport/.test(r.text));
r = await call("GET", "/list");
check("opened in a browser: every game, no address", r.data.servers.length === 2 && !/203\.0\.113|2001:db8|"ip"|mport/.test(r.text));
r = await call("GET", "/list?proto=107");
check("asked the old way: a hidden host isn't there", r.data.servers.length === 0);
r = await call("GET", "/list?proto=104");
check("... and an old game's still is, with its address", r.data.servers.length === 1 && r.data.servers[0].ip === "203.0.113.21");
r = await call("POST", "/ask", {sid}, "198.51.100.70");
check("JOIN is told where one game is", r.data.ok && r.data.ip === "203.0.113.20" && r.data.ip6 === "2001:db8::20" && r.data.port === 7777 && r.data.mport === 40123);
check("... and never its key", !r.text.includes(key));
for (const bad of ["ff".repeat(8), "", undefined, 5]) {
  r = await call("POST", "/ask", {sid: bad}, "198.51.100.71");
  check("no address for session " + JSON.stringify(bad), r.status === 404 && !/203\.0\.113/.test(r.text));
}
for (let i = 0; i < 9; i++) await call("POST", "/ask", {sid}, "198.51.100.70");
r = await call("POST", "/ask", {sid}, "198.51.100.70");
check("ten a minute for one address", r.status === 429 && !/203\.0\.113/.test(r.text));
wake();
r = await call("GET", "/list?proto=107");
check("still hidden after a sleep", r.data.servers.length === 0);
await call("POST", "/leave", {port: 7777}, "203.0.113.20");
r = await call("POST", "/ask", {sid}, "198.51.100.72");
check("an IPv6-only listing", r.data.ip === "" && r.data.ip6 === "2001:db8::20" && r.data.mport === 0);
await call("POST", "/leave", {port: 7777}, "2001:db8::20");
r = await call("POST", "/ask", {sid}, "198.51.100.72");
check("nobody's told after a leave", r.status === 404);

// --- the object put to sleep ---
clock += 1000;
await call("GET", "/list?proto=104");
storage.rows.clear();
wake();
await call("POST", "/announce", {...host, port: 7001}, "203.0.113.50");
await call("POST", "/announce", {...host, port: 7002, sid, key, mport: 40123}, "203.0.113.51");
clock += 30;
wake();
r = await call("GET", "/list?proto=104");
check("asleep and awake: both still listed", r.data.servers.length === 2);
check("... the session with its game, its key never shown", r.data.servers.some((s) => s.sid === sid) && !r.text.includes(key));
wake();
r = await call("POST", "/knock", {sid, port: 50009}, "198.51.100.60");
check("a knock after a sleep reaches the session", r.status === 200);
r = await call("POST", "/wait", {sid, key}, "203.0.113.51");
check("... and the host is told", r.data.knocks.length === 1);
wake();
r = await call("POST", "/wait", {sid, key: "00".repeat(16)}, "198.51.100.61");
check("a wrong key is refused after a sleep", r.status === 403);
await call("POST", "/leave", {port: 7001}, "203.0.113.50");
wake();
r = await call("GET", "/list?proto=104");
check("gone for good after a leave", r.data.servers.length === 1);
check("an alarm is set for the quiet ones", storage.due !== null);
clock += 151;
wake();
storage.due = null;
await reg.alarm();
check("the alarm leaves no address behind (only the day's counts)", [...storage.rows.keys()].every((k) => k.startsWith("stats|"))
  && !/203\.0\.113|198\.51\.100|2001:db8/.test(JSON.stringify([...storage.rows])) && storage.due === null);

// a likely ping
clock += 1000;
wake();
const LONDON = {latitude: "51.50853", longitude: "-0.12574"}, NEWYORK = {latitude: "40.71427", longitude: "-74.00597"};
const SYDNEY = {latitude: "-33.86785", longitude: "151.20732"}, PARIS = {latitude: "48.85341", longitude: "2.3488"};
await call("POST", "/announce", {...quiet, port: 7300}, "203.0.113.80", LONDON);
const msFrom = async (cf, path = "/list?proto=107&names=1") => (await call("GET", path, undefined, "198.51.100.80", cf)).data.servers[0].ms;
const pings = [await msFrom(PARIS), await msFrom(NEWYORK), await msFrom(SYDNEY), await msFrom(LONDON)];
check("a likely ping: London from Paris, New York, Sydney, London: " + pings, pings[0] >= 10 && pings[0] <= 40 && pings[1] >= 80 && pings[1] <= 130
  && pings[2] >= 240 && pings[2] <= 320 && pings[3] >= 10 && pings[3] <= 20 && pings.every((p) => p % 10 === 0));
check("none when Cloudflare can't say (a forged place ignored)", (await msFrom(undefined)) === undefined && (await msFrom({latitude: "", longitude: ""})) === undefined);
r = await call("GET", "/list?proto=107&names=1", undefined, "198.51.100.80", NEWYORK);
check("... and no place in the list, rounded or not", !/51\.5|"at"|latitude|50,0/.test(r.text));
check("only the rounded place is kept", [...storage.rows.values()].some((h) => h.at === "50,0") && !JSON.stringify([...storage.rows]).includes("51.5"));
wake();
check("still there after a sleep", (await msFrom(NEWYORK)) === pings[1]);
await call("POST", "/announce", {...host, proto: 106, port: 7301}, "203.0.113.81", LONDON);
r = await call("GET", "/list?proto=106", undefined, "198.51.100.80", NEWYORK);
check("the old form of the list is as it was", r.data.servers.length === 1 && !("ms" in r.data.servers[0]));
await call("POST", "/leave", {port: 7300}, "203.0.113.80");
await call("POST", "/leave", {port: 7301}, "203.0.113.81");

// the relay's daily count through a sleep
clock += 1000;
wake();
const relayEnv = {TURN_KEY_ID: "kid", TURN_KEY_TOKEN: "secret-token"};
reg.env = relayEnv;
await call("POST", "/announce", {...host, port: 7002, sid, key, mport: 40123}, "203.0.113.51");
for (let i = 0; i < 250; i++) await call("POST", "/relay", {sid}, "198.18.1." + i);
wake();
reg.env = relayEnv;
r = await call("GET", "/list");
check("the stored count isn't taken for a game", r.data.servers.length === 1);
for (let i = 0; i < 550; i++) r = await call("POST", "/relay", {sid}, `198.18.${2 + (i >> 8)}.${i & 255}`);
check("keys up to the daily limit, over a sleep", r.status === 200 && reg.relays.length === 800);
wake();
reg.env = relayEnv;
r = await call("POST", "/relay", {sid}, "198.18.3.1");
check("a sleep doesn't reset the daily limit", r.status === 429);
check("no guest's address is stored with it", !JSON.stringify([...storage.rows]).includes("198.18."));
clock += 86401;
await call("POST", "/announce", {...host, port: 7002, sid, key, mport: 40123}, "203.0.113.51");
r = await call("POST", "/relay", {sid}, "198.18.3.1");
check("... and it's open again a day later", r.status === 200 && reg.relays.length === 1);

// --- the day's counts (/stats) ---
clock = Date.UTC(2026, 11, 20, 1) / 1000;
wake();
reg.env = relayEnv;
reg.hold = 60;
const sid2 = "a1".repeat(8), key2 = "b2".repeat(16);
const game = {port: 7777, name: "STATS TEST", ver: "0.7.9-alpha", proto: 109, sid: sid2, key: key2, hide: true, st: {c: 1, m: 4, ph: "lounge", pw: false}};
const today = async () => (await call("GET", "/stats")).data.days[0];
await call("POST", "/announce", game, "203.0.113.90");
await call("POST", "/announce", {...game, mport: 7777}, "2001:db8::90");
await call("POST", "/announce", {...host, port: 7400}, "203.0.113.91");
let t = await today();
check("a new game counts once over both addresses", t.day === "2026-12-20" && t.games === 2 && t.game_minutes === 2 && t.peak_games === 2);
check("... by version", t.versions["0.7.9-alpha"] === 1 && t.versions["0.6.11-alpha"] === 1);
clock += 60;
await call("POST", "/announce", {...game, st: {...game.st, c: 2}}, "203.0.113.90");
await call("POST", "/announce", {...game, mport: 7777, st: {...game.st, c: 2}}, "2001:db8::90");
await call("POST", "/announce", {...host, port: 7400}, "203.0.113.91");
t = await today();
check("a second pilot: a game joined, one pilot in (not one per address)", t.games_joined === 1 && t.pilots_joined === 1 && t.games === 2);
check("a minute a game, and a minute for each pilot in it", t.game_minutes === 4 && t.pilot_minutes === 2 + 3 && t.peak_pilots === 3);
clock += 60;
await call("POST", "/announce", {...game, st: {...game.st, c: 3, ph: "sortie"}}, "203.0.113.90");
clock += 11;
await call("POST", "/announce", {...game, st: {...game.st, c: 2, ph: "lounge"}}, "203.0.113.90");
clock += 11;
await call("POST", "/announce", {...game, st: {...game.st, c: 3, ph: "sortie"}}, "203.0.113.90");
t = await today();
check("out on a sortie, counted once; each pilot in counted", t.games_sortie === 1 && t.games_joined === 1 && t.pilots_joined === 3);
await call("POST", "/knock", {sid: sid2, port: 50100}, "198.51.100.90");
await call("POST", "/wait", {sid: sid2, key: key2}, "203.0.113.90");
await call("POST", "/knock", {sid: sid2, port: 50101, relay: "198.51.100.201"}, "198.51.100.91");
await call("POST", "/wait", {sid: sid2, key: key2}, "203.0.113.90");
await call("POST", "/knock", {sid: sid2, port: 50102, relay: "198.51.100.201"}, "198.51.100.92");
clock += 11;
await call("POST", "/wait", {sid: sid2, key: key2}, "203.0.113.90");
await call("POST", "/relay", {sid: sid2}, "198.51.100.93");
t = await today();
check("knocks, and the ones the host picked up", t.knocks.direct === 1 && t.knocks.direct_heard === 1 && t.knocks.relay === 2 && t.knocks.relay_heard === 1);
check("relay keys handed out", t.relay_keys === 1);
await call("POST", "/ask", {sid: "ff".repeat(8)}, "198.51.100.94");
await call("POST", "/leave", {port: 7400}, "203.0.113.91");
t = await today();
check("requests by path, and the refused ones by answer", t.requests["/announce"] === 9 && t.requests["/wait"] === 3 && t.requests["/leave"] === 1
  && t.refused["/ask 404"] === 1 && !("/stats" in t.requests) && !("/announce 200" in t.refused));
r = await call("GET", "/stats");
check("no address, name, session or key in the counts", !/203\.0\.113|198\.51\.100|2001:db8|STATS TEST|SHIRANUI|a1a1|b2b2|"seen"/.test(r.text));
clock += 31;  // (the counts are stored at most every 30 s)
await call("GET", "/list?proto=109&names=1");
check("stored with seen: 0 (an older worker drops the row)", storage.rows.get("stats|2026-12-20").seen === 0);
wake();
reg.hold = 60;
clock += 60;
await call("POST", "/announce", {...game, st: {...game.st, c: 3, ph: "sortie"}}, "203.0.113.90");
t = await today();
check("after a sleep: the counts are back, the same game isn't new, joined or out again", t.games === 2 && t.games_joined === 1 && t.games_sortie === 1
  && t.pilots_joined === 3 && t.knocks.relay === 2);
r = await call("GET", "/list?proto=109&names=1");
check("... and the counts aren't taken for a game", r.data.servers.length === 1);
clock += 86400;
await call("POST", "/announce", {...game, st: {...game.st, c: 3, ph: "sortie"}}, "203.0.113.90");
r = await call("GET", "/stats?days=2");
check("a new row at midnight (UTC), newest first", r.data.days.length === 2 && r.data.days[0].day === "2026-12-21" && r.data.days[1].games === 2
  && r.data.days[0].games === 1 && r.data.days[0].game_minutes === 1);  // (the game timed out overnight: it starts again)
for (let i = 0; i < 125; i++) {
  clock += 86400;
  await call("GET", "/list");
}
r = await call("GET", "/stats?days=999");
check("120 days kept, in memory and in storage", r.data.days.length === 120 && [...storage.rows.keys()].filter((k) => k.startsWith("stats|")).length === 120);
r = await call("POST", "/stats", {});
check("POST stats refused", r.status === 405);
reg.env = {};

// --- "uip": the host's addresses as address-check servers saw them (0.7.9 on) ---
const sid3 = "c3".repeat(8), key3 = "d4".repeat(16);
const day3 = new Date(clock * 1000).toISOString().slice(0, 10);
const oldRow = {...(await call("GET", "/stats")).data.days[0], seen: 0};
delete oldRow.games_more_ips;
await storage.put("stats|" + day3, oldRow);  // (a row stored before the count existed)
wake();
const two = {port: 7777, name: "TWO ADDRESSES", ver: "0.7.9-alpha", proto: 109, sid: sid3, key: key3, hide: true,
  uip: ["203.0.113.31", "203.0.113.30", "10.0.0.5", "127.0.0.1", "not an ip", 7, "203.0.113.31", "198.51.100.1", "198.51.100.2",
    "198.51.100.3"]};
await call("POST", "/announce", two, "203.0.113.30");
r = await call("POST", "/ask", {sid: sid3}, "198.51.100.75");
check("JOIN is told the host's other addresses: public IPv4 only, each once, not the list's own, four at most",
  JSON.stringify(r.data.uip) === JSON.stringify(["203.0.113.31", "198.51.100.1", "198.51.100.2"]) && r.data.ip === "203.0.113.30");
r = await call("GET", "/list?proto=109&names=1");
check("... and the list never shows them", r.data.servers.length === 1 && !/203\.0\.113|198\.51\.100|uip/.test(r.text));
t = await today();
check("a game with an address the list didn't see is counted, and an older stored row starts that count at 0", t.games_more_ips === 1);
clock += 60;
await call("POST", "/announce", {...two, mport: 7777, uip: ["198.51.100.9"]}, "2001:db8::30");
clock += 60;
await call("POST", "/announce", two, "203.0.113.30");
wake();
clock += 60;
await call("POST", "/announce", two, "203.0.113.30");
t = await today();
r = await call("POST", "/ask", {sid: sid3}, "198.51.100.75");
check("counted once over IPv4, IPv6 and a sleep; the IPv6 listing's addresses are passed on too", t.games_more_ips === 1
  && JSON.stringify(r.data.uip) === JSON.stringify(["203.0.113.31", "198.51.100.1", "198.51.100.2", "198.51.100.9"]));
await call("POST", "/announce", {...two, port: 7780, sid: "e5".repeat(8), key: "f6".repeat(16), uip: ["203.0.113.40"]}, "203.0.113.40");
await call("POST", "/announce", {...two, port: 7781, sid: "e7".repeat(8), key: "f8".repeat(16), uip: undefined}, "203.0.113.41");
r = await call("POST", "/ask", {sid: "e7".repeat(8)}, "198.51.100.75");
t = await today();
check("one the list saw on its only address, or one that doesn't say, isn't", t.games_more_ips === 1 && JSON.stringify(r.data.uip) === "[]");

r = await call("GET", "/announce");
check("GET announce refused", r.status === 405);
for (const [set, want] of [["0.8.1-alpha", "0.8.1-alpha"], [undefined, ""], ["<b>0.9</b>", ""], ["1.0", "1.0"]]) {
  env.LATEST = set;
  r = await call("GET", "/version");
  check(`the latest version: ${set} -> "${want}"`, r.status === 200 && r.data.latest === want);
}
r = await call("POST", "/version", {});
check("only read, never set", r.status === 404);
r = await call("GET", "/elsewhere");
check("unknown path 404", r.status === 404);

console.log(fails ? `${fails} FAILED` : "ALL PASS");
process.exit(fails ? 1 : 0);

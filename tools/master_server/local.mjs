// Run worker.js on this PC, for testing the game against it: `node tools/master_server/local.mjs [port] [nat] [symmetric] [shut] [turn=DIR] [latest=VERSION]`
// (default 8787), then start the game with --master=http://localhost:8787 and, for the no-open-ports join
// (scripts/punch.gd), --stun=127.0.0.1:<port+1>,127.0.0.1:<port+2>. Listens on this PC only, IPv4 and IPv6.
import http from "node:http";
import dgram from "node:dgram";
import path from "node:path";
import {createRequire} from "node:module";
import worker, {Registry} from "./worker.js";

const port = Number(process.argv[2] || 8787);

// turn=DIR: a relay too (scripts/relay.gd): the node-turn package installed in DIR, on port+3. We stand in for
// Cloudflare's key service; the keys are the same every time.
const turnDir = (process.argv.find((a) => a.startsWith("turn=")) || "").slice(5);
const turnEnv = turnDir ? {TURN_KEY_ID: "local", TURN_KEY_TOKEN: "local", TURN_API: "http://127.0.0.1:" + port} : {};
if (turnDir) {
  const Turn = createRequire(path.resolve(turnDir, "x.js"))("node-turn");
  new Turn({listeningPort: port + 3, listeningIps: ["127.0.0.1"], relayIps: ["127.0.0.1"], authMech: "long-term",
    credentials: {guest: "relay-pass"}, realm: "local.test", debugLevel: "INFO", log: () => {}}).start();
}
const reg = new Registry({}, turnEnv);
const env = {LATEST: (process.argv.find((a) => a.startsWith("latest=")) || "").slice(7), REGISTRY: {idFromName: () => "main", get: () => ({fetch: (req) => reg.fetch(req)})}};

async function handle(req, res) {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const body = Buffer.concat(chunks);
  if (req.url.startsWith("/v1/turn/keys/")) {
    res.writeHead(201, {"content-type": "application/json"});
    res.end(JSON.stringify({iceServers: [{urls: ["stun:127.0.0.1:1"]}, {urls: [`turn:127.0.0.1:${port + 3}?transport=udp`], username: "guest", credential: "relay-pass"}]}));
    return;
  }
  const ip = (req.socket.remoteAddress || "").replace(/^::ffff:/, "");
  const q = new Request("http://127.0.0.1:" + port + req.url, {
    method: req.method,
    headers: {"cf-connecting-ip": ip, "content-type": req.headers["content-type"] || ""},
    body: req.method === "POST" ? body : undefined,
  });
  // (Cloudflare's word on where they are: hosts in New York, whoever reads the list in London, so there's a ping to guess)
  Object.defineProperty(q, "cf", {value: req.method === "POST" ? {latitude: "40.7", longitude: "-74"} : {latitude: "51.5", longitude: "-0.1"}});
  const r = await worker.fetch(q, env);
  const text = await r.text();
  console.log(`${req.method} ${req.url} from ${ip} -> ${r.status} ${text.slice(0, 300)}`);
  res.writeHead(r.status, {"content-type": r.headers.get("content-type") || "text/plain"});
  res.end(text);
}
http.createServer(handle).listen(port, "127.0.0.1", () => console.log(`local master on http://127.0.0.1:${port}`));
http.createServer(handle).on("error", (e) => console.log("no IPv6 here: " + e.message)).listen(port, "::1");

// Two address-check (STUN) servers: each answers a binding request with the address it came from.
//
// With "nat" as an argument they also play a home router in front of every copy of the game that asks: it is shown a
// port of the router's, not its own. The router passes a packet in only from a port its own PC has sent to first,
// and drops the rest (a port-restricted router, the common strict kind). "symmetric": a new port per server too.
// "shut": it passes nothing in at all.
const NAT = process.argv.includes("nat"), SYMMETRIC = process.argv.includes("symmetric"), SHUT = process.argv.includes("shut");
const pcs = new Map();  // the game's own port -> {own, port: the router's, sock, sentTo: Set}
let passed = 0, dropped = 0;

async function router(own) {
  if (pcs.has(own)) return pcs.get(own);
  const pc = {own, port: 0, sock: dgram.createSocket("udp4"), sentTo: new Set()};
  pcs.set(own, pc);
  // What arrives here was sent to this PC's router by the game on port `from.port`.
  pc.sock.on("message", (m, from) => {
    const by = pcs.get(from.port);
    if (!by) { dropped++; return; }  // (no router of its own: never asked)
    by.sentTo.add(pc.port);
    if (SHUT || !pc.sentTo.has(by.port)) {
      if (dropped++ < 5) console.log(`ROUTER ${pc.port}: dropped ${m.length} bytes from ${by.port}, a stranger`);
      return;
    }
    if (passed++ === 0) console.log(`ROUTER ${pc.port}: let the first packet in, from ${by.port}`);
    by.sock.send(m, pc.own, "127.0.0.1");
  });
  pc.sock.on("error", () => {});
  await new Promise((done) => pc.sock.bind(0, "127.0.0.1", done));
  pc.port = pc.sock.address().port;
  return pc;
}

for (const p of [port + 1, port + 2]) {
  const s = dgram.createSocket("udp4");
  s.on("message", async (m, from) => {
    if (m.length < 20 || m.readUInt16BE(0) !== 1) return;
    let shown = NAT ? (await router(from.port)).port : from.port;
    if (SYMMETRIC) shown += p - port;
    const out = Buffer.alloc(32);
    out.writeUInt16BE(0x0101, 0);
    out.writeUInt16BE(12, 2);
    m.copy(out, 4, 4, 20);
    out.writeUInt16BE(0x0020, 20);
    out.writeUInt16BE(8, 22);
    out[25] = 1;
    out.writeUInt16BE(shown ^ 0x2112, 26);
    from.address.split(".").forEach((b, i) => { out[28 + i] = Number(b) ^ m[4 + i]; });
    s.send(out, from.port, from.address);
  });
  s.bind(p, "127.0.0.1");
}
if (NAT) process.on("SIGTERM", () => process.exit(0));

// A very small TURN server (RFC 8656, UDP, localhost), enough for scripts/relay.gd: tools/rejoin/run.sh puts it where
// tools/master_server/local.mjs looks for the npm package node-turn, so nothing is downloaded. It checks no signatures.
// While the file in REJOIN_CUT exists it passes nothing: a dead line.
const dgram = require("dgram"), fs = require("fs"), crypto = require("crypto");
const COOKIE = Buffer.from([0x21, 0x12, 0xa4, 0x42]);
const cut = () => process.env.REJOIN_CUT && fs.existsSync(process.env.REJOIN_CUT);
const attr = (k, v) => {
  const h = Buffer.alloc(4);
  h.writeUInt16BE(k, 0); h.writeUInt16BE(v.length, 2);
  return Buffer.concat([h, v, Buffer.alloc((4 - (v.length % 4)) % 4)]);
};
const msg = (type, id, at) => {
  const b = Buffer.concat(at), h = Buffer.alloc(4);
  h.writeUInt16BE(type, 0); h.writeUInt16BE(b.length, 2);
  return Buffer.concat([h, COOKIE, id, b]);
};
const xor = (ip, port) => {
  const b = Buffer.alloc(8);
  b[1] = 1; b.writeUInt16BE(port ^ 0x2112, 2);
  ip.split(".").forEach((o, i) => { b[4 + i] = Number(o) ^ COOKIE[i]; });
  return b;
};
const unxor = (b) => ({ip: [0, 1, 2, 3].map((i) => b[4 + i] ^ COOKIE[i]).join("."), port: b.readUInt16BE(2) ^ 0x2112});
module.exports = class {
  constructor(o) { this.port = o.listeningPort; }
  start() {
    const main = dgram.createSocket("udp4"), all = new Map();
    main.on("error", () => {});
    main.on("message", (m, r) => {
      if (cut() || m.length < 20) return;
      const key = r.address + ":" + r.port, type = m.readUInt16BE(0), id = m.subarray(8, 20), at = {};
      for (let i = 20; i + 4 <= m.length;) {
        const n = m.readUInt16BE(i + 2);
        at[m.readUInt16BE(i)] = m.subarray(i + 4, i + 4 + n);
        i += 4 + ((n + 3) & ~3);
      }
      const say = (t, a = []) => main.send(msg(t, id, a), r.port, r.address);
      if (type === 0x0003) {
        if (!at[0x0006]) return say(0x0113, [attr(9, Buffer.from([0, 0, 4, 1])), attr(0x14, Buffer.from("local.test")), attr(0x15, Buffer.from("nonce"))]);
        const s = dgram.createSocket("udp4"), a = {s, ch: 0, peer: null};
        s.on("error", () => {});
        s.on("message", (d, p) => {
          if (cut()) return;
          if (a.ch && a.peer.port === p.port) {
            const h = Buffer.alloc(4);
            h.writeUInt16BE(a.ch, 0); h.writeUInt16BE(d.length, 2);
            main.send(Buffer.concat([h, d]), r.port, r.address);
          } else main.send(msg(0x0017, crypto.randomBytes(12), [attr(0x12, xor(p.address, p.port)), attr(0x13, d)]), r.port, r.address);
        });
        s.bind(0, "127.0.0.1", () => { all.set(key, a); console.log("TURN a way opened"); say(0x0103, [attr(0x16, xor("127.0.0.1", s.address().port))]); });
        return;
      }
      const a = all.get(key);
      if (!a) return;
      if (type === 0x0016) { const p = unxor(at[0x12]); a.s.send(at[0x13], p.port, p.ip); }
      if (type === 0x0008) say(0x0108);
      if (type === 0x0009) { a.ch = at[0x0c].readUInt16BE(0); a.peer = unxor(at[0x12]); say(0x0109); }
      if (type === 0x0004) say(0x0104);
    });
    main.bind(this.port, "127.0.0.1");
  }
};

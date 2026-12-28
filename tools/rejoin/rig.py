"""The line between a guest and a host on this PC, for tools/rejoin/run.sh: everything goes through until CUT exists.
  python rig.py GUEST_PORT HOST_PORT CUT [LIST_PORT REAL_LIST_PORT]
UDP GUEST_PORT -> HOST_PORT and the status ports above them; with a list, HTTP LIST_PORT -> REAL_LIST_PORT, which gives
guests GUEST_PORT for HOST_PORT. Prints one line per list request. Localhost only."""
import http.server, json, os, select, socket, sys, threading, time, urllib.request, urllib.error

near, far, cut = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]


def line(a, b):
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.bind(("127.0.0.1", a))
    quiet(sock)
    out = {}
    while True:
        ready, _, _ = select.select([sock] + [s for s, _ in out.values()], [], [], 0.05)
        shut = os.path.exists(cut)
        for s in ready:
            try:
                data, at = s.recvfrom(65535)
            except OSError:
                continue
            if shut:
                continue
            if s is sock:
                if at not in out:
                    n = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                    n.bind(("127.0.0.1", 0))
                    quiet(n)
                    out[at] = (n, at)
                out[at][0].sendto(data, ("127.0.0.1", b))
            else:
                for n, who in out.values():
                    if n is s:
                        sock.sendto(data, who)


def quiet(s):  # (Windows: a port nobody has must not raise on the next read)
    if hasattr(socket, "SIO_UDP_CONNRESET"):
        s.ioctl(socket.SIO_UDP_CONNRESET, False)
    elif os.name == "nt":
        import ctypes
        from ctypes import wintypes
        n = wintypes.DWORD()
        off = wintypes.DWORD(0)
        ctypes.windll.ws2_32.WSAIoctl(ctypes.c_size_t(s.fileno()), 0x9800000C, ctypes.byref(off), 4, None, 0, ctypes.byref(n), None, None)


class Front(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"

    def go(self):
        body = self.rfile.read(int(self.headers.get("content-length") or 0)) or None
        q = urllib.request.Request("http://127.0.0.1:%s%s" % (sys.argv[5], self.path), body, {"content-type": "application/json"}, method=self.command)
        try:
            r = urllib.request.urlopen(q, timeout=60)
            code, text = r.status, r.read()
        except urllib.error.HTTPError as e:
            code, text = e.code, e.read()
        except OSError:
            code, text = 502, b"{}"
        path = self.path.split("?")[0]
        if path in ("/list", "/ask"):
            text = text.replace(b'"port":%d' % far, b'"port":%d' % near)
        ph = ""
        if path == "/announce" and body:
            ph = " ph=" + json.loads(body)["st"]["ph"]
        if path == "/list":
            ph = " ph=" + ",".join(s["st"]["ph"] for s in json.loads(text).get("servers", []))
        print("%.1f LIST %s %d%s" % (time.time() % 100000, path, code, ph), flush=True)
        try:
            self.send_response(code)
            self.send_header("content-type", "application/json")
            self.send_header("content-length", str(len(text)))
            self.end_headers()
            self.wfile.write(text)
        except OSError:
            pass

    do_GET = do_POST = go

    def log_message(self, *a):
        pass


for i in (0, 1):
    threading.Thread(target=line, args=(near + i, far + i), daemon=True).start()
print("rig up", flush=True)
if len(sys.argv) > 5:
    http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[4])), Front).serve_forever()
while True:
    time.sleep(1)

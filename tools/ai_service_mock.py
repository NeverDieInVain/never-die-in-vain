"""A stand-in AI service on this PC, for tools/ai_service_test.sh (scripts/ai_service.gd). Python's own library only.

    python tools/ai_service_mock.py <port>

/ol/...  speaks Ollama's API (/ol/api/chat, /ol/api/tags), no key.   /oa/v1/...  an OpenAI-style one, key "test-key-123".
/redir/v1/... (302) and /redir7/v1/... (307) send everything on to /stolen, which must never be reached (GET /stolen/count: how often it was).
The model's name picks how it behaves:
  good      answers          nothink   HTTP 400 if told not to think         newer   HTTP 400 on max_tokens
  thinker   spends a small token limit thinking: an empty answer     inline  thinks inside the answer, <think>...</think>
  anything else: HTTP 404. The answer says what was asked of it, so the test can check it.
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KEY = "test-key-123"
MODELS = ["good", "nothink", "newer", "thinker", "inline"]
stolen = 0


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, d, headers=()):
        b = json.dumps(d).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        for k, v in headers:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(b)

    def key_ok(self):
        if self.headers.get("Authorization") == "Bearer " + KEY:
            return True
        self.send(401, {"error": {"message": "bad key"}})
        return False

    def elsewhere(self):
        global stolen
        if self.path == "/stolen/count":
            self.send(200, {"n": stolen})
        elif self.path.startswith("/stolen"):
            stolen += 1
            self.send(200, {})
        elif self.path.startswith("/redir"):
            self.send(307 if self.path.startswith("/redir7") else 302, {}, [("Location", "/stolen")])
        else:
            return False
        return True

    def do_GET(self):
        if self.elsewhere():
            return
        if self.path == "/ol/api/tags":
            self.send(200, {"models": [{"name": m} for m in MODELS]})
        elif self.path == "/oa/v1/models":
            if self.key_ok():
                self.send(200, {"object": "list", "data": [{"id": m} for m in MODELS]})
        else:
            self.send(404, {"error": "no such page"})

    def do_POST(self):
        q = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        if self.elsewhere():
            return
        ol = self.path == "/ol/api/chat"
        if not ol and self.path != "/oa/v1/chat/completions":
            return self.send(404, {"error": "no such page"})
        if not ol and not self.key_ok():
            return
        m = q.get("model")
        err = (lambda t: t) if ol else (lambda t: {"message": t})
        if m not in MODELS:
            return self.send(404, {"error": err("model '%s' not found" % m)})
        opt = q.get("options", {}) if ol else q
        switched = "think" in q if ol else "reasoning_effort" in q
        room = opt.get("num_predict") if ol else opt.get("max_completion_tokens", opt.get("max_tokens"))
        if m == "nothink" and switched:
            return self.send(400, {"error": err("'nothink' does not support thinking")})
        if m == "newer" and "max_tokens" in q:
            return self.send(400, {"error": err("Unsupported parameter: 'max_tokens'")})
        text = "[happy] Reading you. room=%s ctx=%s switch=%s auth=%s msgs=%d" % (
            room, opt.get("num_ctx"), switched, "Authorization" in self.headers, len(q["messages"]))
        fin = "stop"
        if m == "thinker" and room < 1000:
            text, fin = "", "length"
        if m == "inline":
            text = "<think>They said hello. I'd better say it back.</think>\n\n" + text
        if ol:
            self.send(200, {"model": m, "message": {"role": "assistant", "content": text, "thinking": "hm"}, "done": True, "done_reason": fin})
        else:
            self.send(200, {"choices": [{"index": 0, "message": {"role": "assistant", "content": text or None}, "finish_reason": fin}]})


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()

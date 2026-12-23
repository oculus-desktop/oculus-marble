#!/usr/bin/python3 -I
"""A stand-in for the model service socket: models, catalog and a streamed chat answer that echoes the last message."""
import http.server, json, os, socketserver, sys

class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def address_string(self): return "unix"
    def log_message(self, *a): pass
    def send_json(self, obj):
        d = json.dumps(obj).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(d))); self.end_headers(); self.wfile.write(d)
    def do_GET(self):
        if self.path == "/oculus/v1/status":
            self.send_json({"enabled": os.environ.get("FAKE_AI_OFF") is None})
        elif os.environ.get("FAKE_AI_OFF") is not None:
            self.send_response(403); self.send_header("Content-Length", "0"); self.end_headers()
        elif self.path == "/v1/models":
            self.send_json({"data": [{"id": "ace"}, {"id": "coder"}, {"id": "tiny"}]})
        elif self.path == "/oculus/v1/catalog":
            self.send_json({"models": [{"id": "ace", "name": "Music", "kind": "music"}, {"id": "coder", "name": "Coder", "kind": "completion", "fim": {"prefix": "<P>", "suffix": "<S>", "middle": "<M>"}}, {"id": "tiny", "name": "Tiny", "kind": "chat", "small": os.environ.get("FAKE_SMALL") is not None}]})
        else:
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers()
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path == "/v1/completions":  # echoes the prompt and the stop list, so a test can see what was sent
            return self.send_json({"choices": [{"text": body["prompt"] + "|" + ",".join(body["stop"]) + "|%d" % body["max_tokens"], "finish_reason": "length" if body["max_tokens"] == 16 else "stop"}]})
        text = body["messages"][-1]["content"]
        self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
        def chunk(s):
            b = s.encode(); self.wfile.write(b"%x\r\n" % len(b) + b + b"\r\n"); self.wfile.flush()
        words = ["echo:", text]
        for i, w in enumerate(words):
            chunk("data: " + json.dumps({"choices": [{"delta": {"content": w}}]}) + "\n\n")
            if text == "slow": import time; time.sleep(2)
        chunk("data: [DONE]\n\n"); self.wfile.write(b"0\r\n\r\n")

sock = sys.argv[1]
if os.path.exists(sock): os.unlink(sock)
class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer): daemon_threads = True
S(sock, H).serve_forever()

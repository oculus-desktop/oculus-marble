#!/usr/bin/python3 -I
"""Like fake-service.py, but chat requests go to a real llama-server on a Unix socket (argv[2]).
Used for checking the Ask panels against a real model, not in the test suite."""
import http.client, http.server, json, os, socket, socketserver, sys

UP = sys.argv[2]

class Conn(http.client.HTTPConnection):
    def __init__(self): super().__init__("localhost")
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.connect(UP)

class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def address_string(self): return "unix"
    def log_message(self, *a): pass
    def send_json(self, obj):
        d = json.dumps(obj).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(d))); self.end_headers(); self.wfile.write(d)
    def do_GET(self):
        if self.path == "/v1/models":
            self.send_json({"data": [{"id": os.environ.get("FRONT_ID", "qwen2.5-0.5b")}]})
        elif self.path == "/oculus/v1/catalog":
            self.send_json({"models": [{"id": os.environ.get("FRONT_ID", "qwen2.5-0.5b"), "name": os.environ.get("FRONT_NAME", "Qwen2.5 0.5B"), "kind": "chat"}]})
        else:
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers()
    def do_POST(self):
        raw = self.rfile.read(int(self.headers["Content-Length"]))
        open("/tmp/llama-front.log", "ab").write(raw + b"\n")
        c = Conn(); c.request("POST", self.path, raw, {"Content-Type": "application/json"})
        r = c.getresponse()
        self.send_response(r.status); self.send_header("Content-Type", r.getheader("Content-Type", "application/json"))
        self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
        while True:
            b = r.read1(4096)
            if not b: break
            self.wfile.write(b"%x\r\n" % len(b) + b + b"\r\n"); self.wfile.flush()
        self.wfile.write(b"0\r\n\r\n")

sock = sys.argv[1]
if os.path.exists(sock): os.unlink(sock)
class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer): daemon_threads = True
S(sock, H).serve_forever()

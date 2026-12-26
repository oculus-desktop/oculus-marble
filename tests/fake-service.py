#!/usr/bin/python3 -I
"""A stand-in for the model service socket: models, catalog and a streamed chat answer that echoes the last message.

Scripted tool calls: FAKE_TOOLS names a JSON file {"rules": [{"when": "<text in the first user message>", "rounds": [round, ...]}]}.
A round is {"reasoning": "...", "content": "...", "tool_calls": [{"name": "...", "arguments": {...}}]} and answers the request whose conversation has
as many assistant messages as the round's position (so a tool result brings the next round). The scripted calls may come from
a message the model "read" (an injected instruction), which is how the tests try to make a model send or forward mail.
FAKE_LOG names a file that gets one line per chat request: {"tools": [names], "roles": [...], "reasoning": [...]}, the last
being the reasoning_content sent back on each assistant message.
Catalog: the model "tiny" is chat; FAKE_TOOLS_OFF makes it a text-only model, FAKE_SMALL a small one."""
import http.server, json, os, socketserver, sys

# FAKE_RANKED adds bigger models to what is installed: a ranked pair, one with more context, and one that does not fit
RANKED = {i: {"id": i, "name": i, "kind": "chat", "small": False, "context": c, "debug_rank": r, "fit": {"placement": p}}
          for i, c, r, p in (("good", 8192, 10, "gpu"), ("best", 8192, 20, "gpu"), ("wide", 32768, 20, "gpu-offload"), ("huge", 65536, 40, "none"))} \
    if os.environ.get("FAKE_RANKED") else {}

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
            self.send_json({"data": [{"id": "ace"}, {"id": "coder"}, {"id": "tiny"}] + [{"id": i} for i in RANKED]})
        elif self.path == "/oculus/v1/models":
            small = os.environ.get("FAKE_SMALL") is not None
            models = [
                {"id": "tiny", "name": "Qwen3 4B", "kind": "chat", "provider": "oculus", "where": "local", "device": "npu", "small": small, "tools": False},
                {"id": "mid", "name": "Qwen3 8B", "kind": "chat", "provider": "oculus", "where": "local", "device": "gpu", "small": False, "tools": True},
                {"id": "coder", "name": "Coder", "kind": "completion", "provider": "oculus", "where": "local", "device": "gpu", "small": False, "tools": False},
            ]
            if os.environ.get("FAKE_REMOTE") is not None:  # a paired computer and a cloud provider, as they will be listed
                models += [
                    {"id": "shed:devstral", "name": "Devstral Small 2", "kind": "coding", "provider": "oculus", "where": "paired:Workshop PC", "device": "gpu", "small": False, "tools": True},
                    {"id": "claude:model", "name": "Claude", "kind": "chat", "provider": "anthropic", "where": "cloud:anthropic", "device": "", "small": False, "tools": True},
                ]
            if os.environ.get("FAKE_ONLY_TOOLS") is not None:  # only models that can call tools, so a panel picks one
                models = [m for m in models if m["kind"] != "chat" or m["tools"]]
            self.send_json({"models": models})
        elif self.path == "/oculus/v1/installs":
            # FAKE_INSTALL: a download of "ace" that moves on one step at each look: 25%, 50%, 75%, checking, done
            steps = ["downloading", "downloading", "downloading", "verifying", "done"]
            S.looks += 1
            if os.environ.get("FAKE_INSTALL") is None:
                return self.send_json({"installs": []})
            i = min(S.looks, len(steps)) - 1
            self.send_json({"installs": [{"id": "ace", "name": "Music model", "state": steps[i], "done": 1000000 * (i + 1) // 4 if i < 3 else 4000000, "total": 4000000, "speed": 500000, "message": ""}]})
        elif self.path == "/oculus/v1/catalog":
            self.send_json({"models": [{"id": "ace", "name": "Music", "kind": "music"}, {"id": "coder", "name": "Coder", "kind": "completion", "fim": {"prefix": "<P>", "suffix": "<S>", "middle": "<M>"}}, {"id": "tiny", "name": "Tiny", "kind": "chat", "small": os.environ.get("FAKE_SMALL") is not None, "tools": os.environ.get("FAKE_TOOLS_OFF") is None, "fit": {"placement": "npu"}}] + list(RANKED.values())})
        else:
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers()
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path == "/v1/completions":  # echoes the prompt and the stop list, so a test can see what was sent
            return self.send_json({"choices": [{"text": body["prompt"] + "|" + ",".join(body["stop"]) + "|%d" % body["max_tokens"], "finish_reason": "length" if body["max_tokens"] == 16 else "stop"}]})
        if self.path.startswith("/oculus/v1/") and self.path.endswith("/generate"):  # a picture, a song or a video: the request itself, so a test can see it
            kind = self.path.split("/")[3]
            if os.environ.get("FAKE_INSTALLING"):
                d = json.dumps({"error": {"message": "The model is still being installed.", "type": "model_installing", "installing": "ace"}}).encode()
                self.send_response(409); self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(d))); self.end_headers(); return self.wfile.write(d)
            if os.environ.get("FAKE_NO_MEDIA"):
                d = json.dumps({"error": {"message": "No image model is installed."}}).encode()
                self.send_response(404); self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(d))); self.end_headers(); return self.wfile.write(d)
            ctype = {"images": "image/png", "videos": "video/webm", "music": "audio/mpeg"}.get(kind, "application/octet-stream")
            d = ("FAKE-%s|" % kind).encode() + json.dumps(body, sort_keys=True).encode()
            self.send_response(200); self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(d))); self.end_headers()
            return self.wfile.write(d)
        if body.get("model", "").startswith("claude:"):  # the checks the service makes before a cloud model, in its words
            def refuse(kind, message):
                d = json.dumps({"error": {"message": message, "type": kind}}).encode()
                self.send_response(403); self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(d))); self.end_headers(); self.wfile.write(d)
            if self.headers.get("X-Oculus-Private"):
                return refuse("private_content", "This is private, so it is not sent to Anthropic.")
            if self.headers.get("X-Oculus-App") != "org.example.App":
                return refuse("cloud_never", "Who is asking is unknown.")
            if self.headers.get("X-Oculus-Consent") != "yes":
                return refuse("consent_required", "The person has not agreed to send this to Anthropic yet.")
        text = body["messages"][-1]["content"]
        if body.get("response_format"):  # a JSON answer in one piece, saying what was asked for
            content = json.dumps({"text": text, "schema": body["response_format"]["json_schema"]["schema"], "stream": body["stream"]})
            if text == "not json": content = "nope"
            if text == "a list": content = "[1]"
            return self.send_json({"choices": [{"message": {"content": content}, "finish_reason": "length" if text == "cut" else "stop"}]})
        if text == "options":  # says what was asked for besides the messages
            text = json.dumps({k: body.get(k) for k in ("chat_template_kwargs", "max_tokens")}, sort_keys=True)
        if os.environ.get("FAKE_LOG"):
            with open(os.environ["FAKE_LOG"], "a") as f:
                f.write(json.dumps({"tools": [t["function"]["name"] for t in body.get("tools", [])], "roles": [m["role"] for m in body["messages"]], "last": text, "system": body["messages"][0]["content"], "reasoning": [m.get("reasoning_content") for m in body["messages"] if m["role"] == "assistant"]}) + "\n")
        self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
        def chunk(s):
            b = s.encode(); self.wfile.write(b"%x\r\n" % len(b) + b + b"\r\n"); self.wfile.flush()
        script = os.environ.get("FAKE_TOOLS")
        if script and body.get("tools"):
            first = next((m["content"] for m in body["messages"] if m["role"] == "user"), "")
            step = sum(1 for m in body["messages"] if m["role"] == "assistant")
            for rule in json.load(open(script))["rules"]:
                if rule["when"] in first:
                    rounds = rule["rounds"]
                    r = rounds[step] if step < len(rounds) else {"content": "done"}
                    if r.get("reasoning"):
                        chunk("data: " + json.dumps({"choices": [{"delta": {"reasoning_content": r["reasoning"]}}]}) + "\n\n")
                    if r.get("content"):
                        chunk("data: " + json.dumps({"choices": [{"delta": {"content": r["content"]}}]}) + "\n\n")
                    for i, c in enumerate(r.get("tool_calls", [])):
                        a = json.dumps(c["arguments"]); half = len(a) // 2
                        chunk("data: " + json.dumps({"choices": [{"delta": {"tool_calls": [{"index": i, "id": "call_%d_%d" % (step, i), "type": "function", "function": {"name": c["name"], "arguments": a[:half]}}]}}]}) + "\n\n")
                        chunk("data: " + json.dumps({"choices": [{"delta": {"tool_calls": [{"index": i, "function": {"arguments": a[half:]}}]}}]}) + "\n\n")
                    chunk("data: " + json.dumps({"choices": [{"delta": {}, "finish_reason": "tool_calls" if r.get("tool_calls") else "stop"}]}) + "\n\n")
                    chunk("data: [DONE]\n\n"); self.wfile.write(b"0\r\n\r\n")
                    return
        words = ["echo:", text]
        for i, w in enumerate(words):
            chunk("data: " + json.dumps({"choices": [{"delta": {"content": w}}]}) + "\n\n")
            if text == "slow": import time; time.sleep(2)
        chunk("data: [DONE]\n\n"); self.wfile.write(b"0\r\n\r\n")

sock = sys.argv[1]
if os.path.exists(sock): os.unlink(sock)
class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True
    looks = 0
S(sock, H).serve_forever()

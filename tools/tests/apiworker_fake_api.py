"""A pretend Claude API on this computer for the tests of tools/apiworker: no key, no money, no other computer.

The first user message may hold "SCRIPT:" and a JSON list with one step for each answer: {"tool": name, "input":
{...}}, {"text": "..."} or both, with "sleep": seconds, "tokens": [in, out], "no_usage": true, "model": "...",
"status": 400 and "error": "...". The results of the tools it asked for are kept in .results."""
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def texts(message):
    content = message.get("content")
    if isinstance(content, str):
        return content
    return "\n".join(b.get("text", "") for b in content if isinstance(b, dict))


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        api = self.server
        body = json.loads(self.rfile.read(int(self.headers["content-length"])))
        api.requests.append((self.path, dict(self.headers), body))
        if "count_tokens" in self.path:
            return self.plain(200, {"input_tokens": 10})
        messages = body["messages"]
        first = "\n".join(texts(m) for m in messages if m["role"] == "user")
        steps = [{"text": "ok"}]
        if "SCRIPT:" in first:
            steps = json.JSONDecoder().raw_decode(first.split("SCRIPT:", 1)[1].strip())[0]
        n = sum(m["role"] == "assistant" for m in messages)
        for m in messages:
            for block in m["content"] if isinstance(m["content"], list) else []:
                if block.get("type") == "tool_result" and block["tool_use_id"] not in api.seen:
                    api.seen.add(block["tool_use_id"])
                    api.results.append(json.dumps(block.get("content")))
        step = steps[min(n, len(steps) - 1)]
        time.sleep(step.get("sleep", 0))
        if step.get("status"):
            return self.plain(step["status"], {"type": "error", "error": {"type": "invalid_request_error",
                                                                          "message": step.get("error", "no")}})
        used_in, used_out = step.get("tokens", [1000, 100])
        model = step.get("model", body["model"])
        blocks = []
        if "text" in step:
            blocks.append(({"type": "text", "text": ""}, {"type": "text_delta", "text": step["text"]}))
        if "tool" in step:
            blocks.append(({"type": "tool_use", "id": f"toolu_{n}_{len(api.requests)}", "name": step["tool"], "input": {}},
                           {"type": "input_json_delta", "partial_json": json.dumps(step["input"])}))
        stop = "tool_use" if "tool" in step else "end_turn"
        start_usage = {"input_tokens": used_in, "output_tokens": 1}
        end_usage = {"output_tokens": used_out}
        if step.get("no_usage"):
            start_usage, end_usage = {}, {}
        events = [("message_start", {"message": {"id": f"msg_{len(api.requests)}", "type": "message", "role": "assistant",
                                                 "model": model, "content": [], "stop_reason": None,
                                                 "stop_sequence": None, "usage": start_usage}})]
        for i, (block, delta) in enumerate(blocks):
            events += [("content_block_start", {"index": i, "content_block": block}),
                       ("content_block_delta", {"index": i, "delta": delta}),
                       ("content_block_stop", {"index": i})]
        events += [("message_delta", {"delta": {"stop_reason": stop, "stop_sequence": None}, "usage": end_usage}),
                   ("message_stop", {})]
        if not body.get("stream"):
            content = [{"type": "text", "text": step.get("text", "ok")}]
            return self.plain(200, {"id": "msg_plain", "type": "message", "role": "assistant", "model": model,
                                    "content": content, "stop_reason": "end_turn",
                                    "usage": {} if step.get("no_usage") else {"input_tokens": used_in, "output_tokens": used_out}})
        self.send_response(200)
        self.send_header("content-type", "text/event-stream")
        self.end_headers()
        for kind, data in events:
            self.wfile.write(f"event: {kind}\ndata: {json.dumps({'type': kind, **data})}\n\n".encode())

    def plain(self, status, data):
        raw = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)


class FakeAPI(ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Handler)
        self.requests, self.results, self.seen = [], [], set()
        threading.Thread(target=self.serve_forever, args=(0.1,), daemon=True).start()

    def handle_error(self, request, address):
        pass        # the worker hung up: that is what some tests do

    @property
    def upstream(self):
        return self.server_address

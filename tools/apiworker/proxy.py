"""The only way out of a job's box: an HTTP server on a Unix socket that passes requests on to the API.

It alone holds the key. It lets through only what costs tokens at known prices and reaches nothing else, sets the
money for a request aside before it leaves, and counts what the answer says was used."""
import http.client
import json
import socket
import socketserver
import threading
from http.server import BaseHTTPRequestHandler

from .config import LONG, PRICES, US_FACTOR

HOST = "api.anthropic.com"
# Only these parts of a request go on. The rest is dropped: among it everything that reaches the network from
# Anthropic's side (mcp_servers, container) or changes a price (fallbacks, speed, service_tier, inference_geo).
FIELDS = ("model", "messages", "system", "tools", "tool_choice", "max_tokens", "stop_sequences", "stream",
          "temperature", "top_p", "top_k", "thinking", "output_config")
LEAST_OUT = 1024


def price_of(model, prompt):
    if model in LONG and prompt > LONG[model][0]:
        return LONG[model][1]
    return PRICES[model]


def cost_of(model, usage):
    """Dollars for one answer. None when the answer doesn't say what it used."""
    if model not in PRICES or not isinstance(usage, dict):
        return None
    got = [usage.get("input_tokens"), usage.get("output_tokens")]
    if not all(isinstance(n, int) and n >= 0 for n in got):
        return None
    write = usage.get("cache_creation_input_tokens") or 0
    hour = (usage.get("cache_creation") or {}).get("ephemeral_1h_input_tokens") or 0
    read = usage.get("cache_read_input_tokens") or 0
    p = price_of(model, got[0] + write + read)
    total = got[0] * p[0] + max(write - hour, 0) * p[1] + hour * p[2] + read * p[3] + got[1] * p[4]
    return total / 1e6 * (US_FACTOR if usage.get("inference_geo") == "us" else 1)


def reaches_out(value):
    """Whether a part of the request makes the API fetch something: a picture or a document given as an address."""
    if isinstance(value, dict):
        source = value.get("source")
        if isinstance(source, dict) and source.get("type") not in ("base64", "text", "content"):
            return True
        return any(reaches_out(v) for v in value.values())
    return isinstance(value, list) and any(reaches_out(v) for v in value)


def check(body):
    """Why a request is not passed on, or None."""
    if body.get("model") not in PRICES:
        return f"no price is known for the model {str(body.get('model'))[:60]!r}"
    tools = body.get("tools") or []
    if not isinstance(tools, list) or any(not isinstance(t, dict) or t.get("type", "custom") != "custom" for t in tools):
        return "only tools that run on this computer are allowed"
    if reaches_out(body.get("messages")) or reaches_out(body.get("system")):
        return "addresses and files for the API to fetch are not allowed"
    return None


class Gate:
    """What a job's requests may cost, and what has happened to them."""

    def __init__(self, conf, ledger, run, job_usd, key, upstream=None):
        self.conf, self.ledger, self.run, self.job_usd, self.key = conf, ledger, run, job_usd, key
        self.upstream = upstream        # (host, port) without TLS: the tests' pretend API
        self.halt = None                # stops the worker
        self.limit = None               # "job", "day" or "month"
        self.offline = False
        self.calls = 0
        self.lock = threading.Lock()

    def connect(self):
        if self.upstream:
            return http.client.HTTPConnection(*self.upstream, timeout=600)
        return http.client.HTTPSConnection(HOST, timeout=600)

    def set_aside(self, body, size):
        """Lower max_tokens to what the money allows and note the dearest case as spent. -> (call, dearest
        input cost, dearest cost), or None when there isn't enough."""
        model = body["model"]
        prompt = int(size / 2.5) + 1000             # more tokens than the text is likely to make
        p = price_of(model, prompt)
        dear_in = prompt * max(p[0], p[2]) / 1e6
        with self.lock:
            m = self.ledger.money(self.conf)
            left, which = min((m["month_left"], "month"), (m["day_left"], "day"),
                              (self.job_usd - self.ledger.job_spent(self.run), "job"))
            fits = int((left - dear_in) / (p[4] / 1e6))
            wanted = body.get("max_tokens")
            if not isinstance(wanted, int) or wanted < 1 or fits < min(LEAST_OUT, wanted):
                self.limit = which
                return None
            body["max_tokens"] = min(wanted, fits)
            dear = dear_in + body["max_tokens"] * p[4] / 1e6
            return self.ledger.reserve(self.run, model, dear), dear_in, dear


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"

    def log_message(self, *a):
        pass

    def address_string(self):
        return "box"

    def refuse(self, status, text, kind="invalid_request_error"):
        data = json.dumps({"type": "error", "error": {"type": kind, "message": "apiworker: " + text}}).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.refuse(404, "not here", "not_found_error")

    do_HEAD = do_PUT = do_DELETE = do_CONNECT = do_GET

    def do_POST(self):
        try:
            self.post()
        except (BrokenPipeError, ConnectionError):
            pass

    def post(self):
        gate = self.server.gate
        path = self.path.split("?")[0]
        if path not in ("/v1/messages", "/v1/messages/count_tokens"):
            return self.refuse(404, "not here", "not_found_error")
        try:
            size = int(self.headers.get("content-length") or 0)
            if not 0 < size <= 12 << 20:
                raise ValueError
            given = json.loads(self.rfile.read(size))
            body = {k: given[k] for k in FIELDS if k in given}
        except (ValueError, TypeError, RecursionError):
            return self.refuse(400, "the request is not understood")
        if why := check(body):
            if body.get("model") not in PRICES:
                gate.halt = why
            return self.refuse(403, why, "permission_error")
        if gate.halt:
            return self.refuse(403, "the worker is stopped: " + gate.halt, "permission_error")
        counting = path.endswith("count_tokens")
        held = None
        if counting:
            body.pop("max_tokens", None)
            body.pop("stream", None)
        else:
            held = gate.set_aside(body, size)
            if not held:
                return self.refuse(400, f"the money limit of the {gate.limit} is reached")
            gate.calls += 1
        data = json.dumps(body).encode()
        headers = {"content-type": "application/json", "x-api-key": gate.key, "accept-encoding": "identity",
                   "content-length": str(len(data))}
        for name in ("anthropic-version", "anthropic-beta"):
            if self.headers.get(name):
                headers[name] = self.headers[name]
        headers.setdefault("anthropic-version", "2023-06-01")
        conn = gate.connect()
        try:
            try:
                conn.connect()
            except OSError:
                gate.offline = True
                held and gate.ledger.settle(held[0], 0, "not sent")
                return self.refuse(502, "the API can't be reached", "api_error")
            try:
                conn.request("POST", self.path, data, headers)
                answer = conn.getresponse()
            except (OSError, http.client.HTTPException):
                gate.offline = True                     # it may have arrived: the dearest case stays counted
                held and gate.ledger.settle(held[0], held[2], "no answer")
                return self.refuse(502, "the API gave no answer", "api_error")
            self.pass_back(gate, answer, body["model"], held)
        finally:
            conn.close()

    def pass_back(self, gate, answer, model, held):
        streamed = "event-stream" in (answer.getheader("content-type") or "")
        if answer.status != 200 or not streamed:
            try:
                data = answer.read()
            except (OSError, http.client.HTTPException):
                gate.offline = True
                held and gate.ledger.settle(held[0], held[2], "cut off")
                return self.refuse(502, "the API's answer broke off", "api_error")
            if answer.status != 200:
                held and gate.ledger.settle(held[0], 0, f"error {answer.status}")
                if b"credit balance is too low" in data:
                    gate.halt = "the credits are used up"
                elif answer.status in (401, 403):
                    gate.halt = f"the API refused the key (error {answer.status})"
            elif held:
                try:
                    got = json.loads(data)
                    self.count(gate, held, got.get("model") or model, got.get("usage"), True)
                except (ValueError, AttributeError):
                    self.count(gate, held, model, None, True)
            data = data.replace(gate.key.encode(), b"[key]")
            self.send_response(answer.status)
            self.send_header("content-type", answer.getheader("content-type") or "application/json")
            self.send_header("content-length", str(len(data)))
            for name in ("retry-after", "request-id"):
                if answer.getheader(name):
                    self.send_header(name, answer.getheader(name))
            self.end_headers()
            self.wfile.write(data)
            return
        usage, whole, failed, gone = {}, False, False, False
        try:
            self.send_response(200)
            self.send_header("content-type", "text/event-stream")
            self.end_headers()
            while line := answer.readline(8 << 20):
                if line.startswith(b"data:"):
                    try:
                        event = json.loads(line[5:])
                        kind = event.get("type")
                        if kind == "message_start":
                            model = event["message"].get("model") or model
                            usage.update(event["message"].get("usage") or {})
                            usage.pop("output_tokens", None)        # the count so far, not the answer's
                        elif kind == "message_delta":
                            usage.update({k: v for k, v in (event.get("usage") or {}).items() if v is not None})
                        elif kind == "message_stop":
                            whole = True
                        elif kind == "error":
                            failed = True
                    except (ValueError, AttributeError, KeyError, TypeError):
                        pass
                try:
                    self.wfile.write(line.replace(gate.key.encode(), b"[key]"))
                    self.wfile.flush()
                except OSError:
                    gone = True
                    break
        except (OSError, http.client.HTTPException):
            gate.offline = True
        finally:
            if held:
                self.count(gate, held, model, usage, whole and not failed and not gone)

    def count(self, gate, held, model, usage, whole):
        """Note what the answer cost. A whole answer without a count, or from a model without a price, stops the
        worker; what broke off counts as its input and the longest answer it could have had."""
        call, dear_in, dear = held
        cost = cost_of(model, usage) if whole else None
        if cost is not None:
            if (usage.get("server_tool_use") or {}) and any(usage["server_tool_use"].values()):
                gate.halt = "the API ran a tool of its own, whose price is not counted"
            tokens = (usage["input_tokens"] + (usage.get("cache_creation_input_tokens") or 0)
                      + (usage.get("cache_read_input_tokens") or 0), usage["output_tokens"])
            return gate.ledger.settle(call, cost, "counted", tokens)
        if whole:
            gate.halt = ("the API answered for a model without a known price" if model not in PRICES
                         else "an answer came without a count of its use")
        gate.ledger.settle(call, dear, "not counted")


class Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True

    def __init__(self, path, gate):
        self.gate = gate
        self.open = set()
        super().__init__(str(path), Handler)
        threading.Thread(target=self.serve_forever, args=(0.1,), daemon=True).start()

    def process_request(self, request, address):
        self.open.add(request)
        super().process_request(request, address)

    def shutdown_request(self, request):
        self.open.discard(request)
        super().shutdown_request(request)

    def close(self):
        self.shutdown()
        for s in list(self.open):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
        self.server_close()

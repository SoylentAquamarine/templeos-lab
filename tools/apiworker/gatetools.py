"""The CalicOS tools for a job's box: tools/calicos_mcp.py runs out here, with a config that knows only "qemu",
behind a filter for what the box may ask. The box reaches it through one Unix socket."""
import json
import os
import socket
import subprocess
import sys
import threading
from pathlib import Path

from .config import APP
from .inbox import TOOLS

# Arguments that name files of this computer, or go on to a test's command line.
DROPPED = ("image", "worktree", "args")


def allowed(message):
    """(what to pass on, None), or (None, why not)."""
    if not isinstance(message, dict):
        return None, "one message at a time"
    if message.get("method") == "tools/call":
        params = message.get("params")
        if not isinstance(params, dict) or params.get("name") not in TOOLS:
            return None, "there is no such tool"
        args = params.get("arguments", {})
        if not isinstance(args, dict) or args.get("machine", "qemu") != "qemu":
            return None, "only the machine qemu is there"
        params["arguments"] = {k: v for k, v in args.items() if k not in DROPPED}
    return message, None


class Tools:
    def __init__(self, conf, path, folder, tree, image):
        config = {"machines": {"qemu": {"kind": "qemu", "image": str(image)}}, "worktrees": [str(tree)],
                  "state": str(folder / "mcp"), "onbox": "/bin/false", "logs": False,
                  "fleet": str(APP / "tools/apiworker/boxfleet"), "ssh_command": str(APP / "tools/apiworker/boxssh")}
        for name in ("boxfleet", "boxssh"):     # started by name: a checkout with core.filemode off loses the bit
            os.chmod(APP / "tools/apiworker" / name, 0o755)
        self.config = folder / "machines.json"
        self.config.write_text(json.dumps(config))
        self.env = dict(os.environ, APIWORKER_FLEET=conf["fleet"])
        self.servers = []
        self.listener = socket.socket(socket.AF_UNIX)
        self.listener.bind(str(path))
        self.listener.listen()
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            try:
                caller, _ = self.listener.accept()
            except OSError:
                return
            threading.Thread(target=self.one, args=(caller,), daemon=True).start()

    def one(self, caller):
        server = subprocess.Popen([sys.executable, "-B", str(APP / "tools/calicos_mcp.py"), "--config", str(self.config)],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=self.env)
        self.servers.append(server)
        writing = threading.Lock()
        home = str(Path.home()).encode()

        def answer(data):
            with writing:
                caller.sendall(data)

        def back():
            try:
                for line in server.stdout:
                    answer(line.replace(home, b"~"))
            except OSError:
                pass

        thread = threading.Thread(target=back, daemon=True)
        thread.start()
        try:
            with caller.makefile("rb") as lines:
                while line := lines.readline(1 << 20):
                    try:
                        message = json.loads(line)
                    except (ValueError, RecursionError):
                        continue
                    passed, why = allowed(message)
                    if passed is None:
                        if isinstance(message, dict) and "id" in message:
                            answer(json.dumps({"jsonrpc": "2.0", "id": message["id"],
                                               "error": {"code": -32602, "message": why}}).encode() + b"\n")
                        continue
                    server.stdin.write(json.dumps(passed).encode() + b"\n")
                    server.stdin.flush()
        except (OSError, ValueError):
            pass
        finally:
            try:
                server.stdin.close()            # the server ends what runs, and its virtual machine
            except OSError:
                pass

    def close(self):
        self.listener.close()
        for server in self.servers:
            try:
                server.stdin.close()
            except OSError:
                pass
        for server in self.servers:
            try:
                server.wait(30)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()



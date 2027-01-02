"""Inside the box of boxrun.py: tools/calicos_mcp_guest.py, and its SSH port as a socket in the guest's folder,
the only thing that leads into the box."""
import json
import os
import socket
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, "/app")
sys.path.insert(0, str(Path(__file__).resolve().parent))
import sockets  # noqa: E402
from tools import calicos_mcp_guest  # noqa: E402


def door(folder):
    while True:
        try:
            port = json.loads((folder / "guest.json").read_text())["port"]
            break
        except (OSError, ValueError, KeyError):
            time.sleep(0.5)
    listener = socket.socket(socket.AF_UNIX)
    os.chdir(folder)                    # the path of a Unix socket may only be short
    listener.bind("ssh.sock")
    listener.listen()
    sockets.serve(listener, lambda: socket.create_connection(("127.0.0.1", port), timeout=30))


folder = Path(sys.argv[2])
threading.Thread(target=door, args=(folder,), daemon=True).start()
sys.argv = [sys.argv[0], sys.argv[1], str(folder), sys.argv[3]]
sys.exit(calicos_mcp_guest.main())

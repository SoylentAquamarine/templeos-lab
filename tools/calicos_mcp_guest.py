#!/usr/bin/env python3
"""The machine "qemu" of tools/calicos_mcp.py: CalicOS in QEMU with SSH on this computer's loopback.

    fleet run --here --prio side WORKTREE IMAGE tools/calicos_mcp_guest.py FOLDER PARENT

Only through fleet (or vmslot): never started directly (AGENTS.md). The keys are made for this start, in FOLDER;
the real keys are not used. FOLDER/guest.json says how to reach it. It ends when FOLDER/stop appears, when FOLDER/used
wasn't touched for 300 s, or when the process PARENT is gone. The image is only read: a copy is started.
"""
import json
import os
import socket
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.tests.ssh_guest import Guest  # noqa: E402
from tools.tests.ssh_server_vm import keys_file  # noqa: E402

IDLE = 300


def main():
    image, folder, parent = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])

    def wanted():
        try:
            os.kill(parent, 0)
            return not (folder / "stop").exists() and time.time() - (folder / "used").stat().st_mtime < IDLE
        except OSError:
            return False

    if not wanted():
        return 0
    with socket.create_server(("127.0.0.1", 0)) as s:
        port = s.getsockname()[1]
    guest = Guest(image, folder, extra=[("etc/ssh/Keys.HC", keys_file(folder))],
                  nic=f"user,model=e1000,hostfwd=tcp:127.0.0.1:{port}-:22")
    try:
        for _ in range(90):             # loaded early, listening late
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=2) as s:
                    s.settimeout(2)
                    if s.recv(4) == b"SSH-":
                        break
            except OSError:
                pass
            time.sleep(1)
        else:
            print("no SSH server answered in the guest")
            return 1
        (folder / "guest.new").write_text(json.dumps(
            {"port": port, "key": str(folder / "user"), "known": str(folder / "known")}))
        (folder / "guest.new").replace(folder / "guest.json")
        print("up", flush=True)
        (folder / "used").touch()
        while wanted() and guest.vm.poll() is None:
            time.sleep(1)
    finally:
        (folder / "guest.json").unlink(missing_ok=True)
        guest.stop()
        guest.raw.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())

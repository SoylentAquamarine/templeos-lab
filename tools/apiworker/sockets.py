"""Small relays between sockets, pipes and addresses. Used inside and outside the boxes; standard library only.

    python3 -I sockets.py connect PATH      stdin and stdout <-> the Unix socket at PATH
"""
import os
import socket
import sys
import threading


def pump(read, write, done=None):
    try:
        while data := read(65536):
            write(data)
    except (OSError, ValueError):
        pass
    finally:
        if done:
            try:
                done()
            except OSError:
                pass


def join(a, b):
    """Two sockets, both ways, until both ends are done."""
    back = threading.Thread(target=pump, args=(b.recv, a.sendall, lambda: a.shutdown(socket.SHUT_WR)), daemon=True)
    back.start()
    pump(a.recv, b.sendall, lambda: b.shutdown(socket.SHUT_WR))
    back.join()
    a.close()
    b.close()


def unix(path):
    s = socket.socket(socket.AF_UNIX)
    s.connect(str(path))
    return s


def serve(listener, connect):
    """Each caller of `listener` gets a connection of its own from connect()."""
    def one(caller):
        try:
            other = connect()
        except OSError:
            caller.close()
            return
        join(caller, other)

    def run():
        while True:
            try:
                caller, _ = listener.accept()
            except OSError:
                return
            threading.Thread(target=one, args=(caller,), daemon=True).start()

    threading.Thread(target=run, daemon=True).start()


def stdio(path):
    folder, name = os.path.split(os.path.abspath(path))
    os.chdir(folder)        # the path of a Unix socket may only be short, and a job's folder is not
    s = unix(name)

    def out(data):
        while data:
            data = data[os.write(1, data):]

    back = threading.Thread(target=pump, args=(s.recv, out), daemon=True)
    back.start()
    pump(lambda n: os.read(0, n), s.sendall, lambda: s.shutdown(socket.SHUT_WR))
    back.join()


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] != "connect":
        sys.exit(__doc__)
    stdio(sys.argv[2])

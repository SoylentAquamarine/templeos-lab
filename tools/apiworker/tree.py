"""A job's copy of the source, and its branch afterwards. git is only ever run in our own repository: what a
box wrote is read as plain files, so nothing in them (hooks, filters, a config) is ever run out here."""
import fnmatch
import hashlib
import os
import subprocess
from pathlib import Path

# A job may not change these: the rules, the worker and its fences, what runs tests out here, and the records.
PROTECTED = ("AGENTS.md", "CLAUDE.md", "*/CLAUDE.md", "*/AGENTS.md", ".claude/*", ".codex/*", ".github/*", "ssh/*",
             ".git*", "tools/apiworker/*", "tools/calicos_mcp*", "tools/fleet*.py", "tools/gate.py", "tools/vmslot.sh",
             "tools/onbox*", "tools/tests/test_apiworker.py", "docs/progress/*", "docs/API-WORKER.md", "ROADMAP.md",
             "*Keys.HC")
IGNORED = ("*.pyc", "*.raw", "*.img", "*.qcow2", "*.iso")
BIGGEST = 1 << 20
MOST = 100


def git(repo, *args, data=None, env=None):
    return subprocess.run(["git", "-C", str(repo), *args], input=data, check=True, capture_output=True,
                          env=dict(os.environ, **env) if env else None).stdout


def listing(repo, base):
    """path -> (mode, sha) of the files of a commit."""
    out = {}
    for entry in git(repo, "ls-tree", "-r", "-z", "--full-tree", base).split(b"\0"):
        if entry:
            meta, path = entry.split(b"\t", 1)
            mode, kind, sha = meta.decode().split()
            if kind == "blob":
                out[os.fsdecode(path)] = (mode, sha)
    return out


def export(repo, base, dest):
    """The files of a commit into an empty folder, exactly."""
    files = listing(repo, base)
    p = subprocess.Popen(["git", "-C", str(repo), "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        for path, (mode, sha) in files.items():
            p.stdin.write(sha.encode() + b"\n")
            p.stdin.flush()
            size = int(p.stdout.readline().split()[2])
            data = p.stdout.read(size + 1)[:-1]
            to = Path(dest) / path
            to.parent.mkdir(parents=True, exist_ok=True)
            if mode == "120000":
                os.symlink(os.fsdecode(data), to)
            else:
                to.write_bytes(data)
                to.chmod(0o755 if mode == "100755" else 0o644)
    finally:
        p.stdin.close()
        p.stdout.close()
        p.wait()


def blob(data):
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def changes(tree, base_files, key=""):
    """(path -> (mode, data) or None for a deleted file, [what was left out and why])"""
    found, left, seen = {}, [], set()
    for folder, dirs, names in os.walk(tree):
        rel = os.path.relpath(folder, tree)
        links = [d for d in dirs if os.path.islink(os.path.join(folder, d))]
        dirs[:] = [d for d in dirs if d not in (".git", "__pycache__") and d not in links
                   and not (rel == "." and d == "build")]
        for name in names + links:
            full = os.path.join(folder, name)
            path = os.path.normpath(os.path.join(rel, name))
            seen.add(path)
            old = base_files.get(path)
            if os.path.islink(full):
                if not old or old[0] != "120000" or blob(os.fsencode(os.readlink(full))) != old[1]:
                    left.append(f"{path} (a link)")
                continue
            if not os.path.isfile(full) or (not old and any(fnmatch.fnmatch(name, i) for i in IGNORED)):
                continue
            info = os.stat(full)
            mode = "100755" if info.st_mode & 0o100 else "100644"
            if info.st_size > BIGGEST:
                if not old or info.st_size > 64 * BIGGEST or blob(Path(full).read_bytes()) != old[1]:
                    left.append(f"{path} (over 1 MB)")
                continue
            with open(full, "rb") as f:
                data = f.read()
            if old and old == (mode, blob(data)):
                continue
            if any(fnmatch.fnmatchcase(path, p) for p in PROTECTED):
                left.append(f"{path} (protected)")
            elif b"sk-ant-api" in data or (key and key.encode() in data):
                left.append(f"{path} (looks like a key)")
            else:
                found[path] = (mode, data)
    for path in base_files:
        if path not in seen and not path.startswith("build/"):
            if any(fnmatch.fnmatchcase(path, p) for p in PROTECTED):
                left.append(f"{path} (protected, deleted)")
            else:
                found[path] = None
    if len(found) > MOST:
        left.append(f"{len(found)} changed files, more than {MOST}: none taken")
        found = {}
    return found, sorted(left)


def commit(repo, base, branch, found, message, scratch):
    """A branch with one commit on `base`. No checkout, no hooks, no filters, and nothing is pushed or merged."""
    if not branch.startswith("claude/api-"):
        raise ValueError(branch)
    env = {"GIT_INDEX_FILE": str(Path(scratch) / "index")}
    git(repo, "read-tree", base, env=env)
    lines = b""
    for path, what in found.items():
        if what is None:
            lines += b"0 " + b"0" * 40 + b"\t" + os.fsencode(path) + b"\0"
        else:
            sha = git(repo, "hash-object", "-w", "--no-filters", "--stdin", data=what[1]).decode().strip()
            lines += f"{what[0]} {sha}\t".encode() + os.fsencode(path) + b"\0"
    git(repo, "update-index", "--add", "-z", "--index-info", data=lines, env=env)
    top = git(repo, "write-tree", env=env).decode().strip()
    new = git(repo, "commit-tree", top, "-p", base, "-m", message).decode().strip()
    git(repo, "update-ref", f"refs/heads/{branch}", new, "0" * 40)     # only if there is no such branch yet
    return new

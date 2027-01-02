#!/usr/bin/env python3
"""Search a finished image for things that must not be in a public one.

  release_check.py IMAGE [--private FILE]

Looks in every file (packed .Z files unpacked) and in every other byte of the image: space no
file uses, the ends of clusters, directories, and between the partitions. A deleted file leaves
its contents there. Packed files are found there too, if they start where a cluster starts and
were in one piece. The image is only read.

Looks for: SSH keys, the private half of the update key, passwords, access tokens, private
addresses, e-mail addresses, our own names and addresses, logs, Atari disks, songs, pictures and
documents, and files that are not in the source. It also asks that THIRD-PARTY.md is there.

Our own names stand in a private file outside the repository (default
~/upd/agents/release/private.txt), one "kind value" a line. Kinds: salt, user, host, address,
mac, network (Wi-Fi name), email, sshkey (the base64 part of a public key). "network -" says
that there is none. What may be in an image is in release_allow.json, each with its reason.

A find is never printed, only its place, its kind and a short hash. The hash is mixed with the
salt from the private file: without that, anyone could find an address by trying them all.

Exit 0: nothing found. 1: something found. 2: the check could not be done.
"""
import argparse
import base64
import collections
import fnmatch
import hashlib
import hmac
import io
import json
import mmap
import os
import re
import struct
import subprocess
import sys
import tarfile
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from calicos_compress import expand  # noqa: E402

PRIVATE = Path.home() / "upd/agents/release/private.txt"
ALLOW = ROOT / "tools/release_allow.json"
SECTOR = 512
PAGE = 4096
KINDS = ("user", "host", "address", "mac", "network", "email", "sshkey")
VERSION_FILE = "System/Kernel/BlkDev/DskNVMe.HC"

TEXT = [(kind, re.compile(rx)) for kind, rx in (
    ("private key", rb"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ("private key", rb"b3BlbnNzaC1rZXktdjE[A-Za-z0-9+/=]*|openssh-key-v1\0"),
    ("private key", rb"ssh_host_seed\s*\[\s*32\s*\]\s*=\s*\{\s*(?:0x)?[0-9A-Fa-f][^}]*"),
    ("public SSH key", rb"ssh_auth_keys\s*\[\s*\d+\s*\]\s*=\s*\{\s*(?:0x)?[0-9A-Fa-f][^}]*"),
    ("public SSH key", rb"(?:ssh-(?:ed25519|rsa|dss)|ecdsa-sha2-\w+)[ \t]+AAAA[A-Za-z0-9+/=]{16,}"),
    ("name of a key file", rb"[Kk\xe5][Ee][Yy][Ss]    [Hh][Cc] |K\0[Ee]\0[Yy]\0[Ss]\0\.\0H\0C\0"),
    ("password", rb"(?i)\b(?:password|passwd|passphrase|pwd|wpa_passphrase|psk)[\"']?[ \t]*[:=][ \t]*"
                 rb"[\"']?[^\s\"';,()]{4,}"),
    ("password", rb"\$(?:1|5|6|y|2[aby])\$[./A-Za-z0-9$]{20,}"),
    ("password", rb"[a-z]{3,8}://[^\s/:@\"]+:[^\s/:@\"]+@"),
    ("access token", rb"gh[pousr]_[A-Za-z0-9]{30,}|github_pat_\w{30,}|sk-[a-z]{3}\w*-[\w-]{20,}|AKIA[A-Z0-9]{16}"),
    ("network name", rb"(?i)\bssid[\"']?[ \t]*[:=][ \t]*[\"']?[^\s\"';,()]{2,}"),
    ("private address", rb"(?<![\d.])(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?![\d]|\.\d)"),
    ("e-mail address", rb"[A-Za-z0-9._+-]{2,}@(?:[A-Za-z0-9-]{2,}\.)+[A-Za-z]{2,6}(?![A-Za-z0-9])"),
    ("development mode", rb"CalicOS development mode \d+: on"),
    ("log", rb"CalicOS boot log, mode \d+|SELFBUILD-DONE \d|BootCurrent 0x[0-9A-Fa-f]{16}"),
)]
HEX32 = re.compile(rb"0[xX][0-9A-Fa-f]{1,2}(?:\s*,\s*0[xX][0-9A-Fa-f]{1,2}){31,}")
DEC32 = re.compile(rb"(?<![\w.])\d{1,3}(?:\s*,\s*\d{1,3}){31,}(?![\w.])")
HEX64 = re.compile(rb"(?<![0-9A-Fa-f])[0-9A-Fa-f]{64}(?![0-9A-Fa-f])")
B64 = re.compile(rb"(?<![A-Za-z0-9+/=])[A-Za-z0-9+/]{43}=")

KEY_NAMES = re.compile(r"(?i)^(ssh)?keys\.hc$|^id_(rsa|dsa|ecdsa|ed25519)|^authorized_keys|^known_hosts|"
                       r"\.(pem|key|ppk|p12|pfx)$")
LOG_NAMES = re.compile(r"(?i)^/?logs/|\.log$|(^|/)(bootlog|tosload)\.txt$")
# The switch that lets everybody in without a password (src/System/Accounts/DevMode.HC), and somebody's accounts.
# Nothing may excuse the switch.
DEV_NAME = re.compile(r"(?i)^etc/developer\.txt$")
ACCOUNTS = re.compile(r"(?i)^(etc/(users|secrets)\.(txt|bak)|accounts\.txt)$")
OWN_NAMES = re.compile(r"(?i)^(users|downloads|documents)/.")
ATARI = re.compile(r"(?i)\.(atr|xfd|dcm|atx|xex|cas|car|a26|a52|a78|st|msa|stx|adf|d64)$")
SONGS = re.compile(r"(?i)\.(mod|xm|s3m|it|mp3|ogg|wav|flac|mid|midi|m4a|aac|wma|sap)$")
PAPERS = re.compile(r"(?i)\.(jpe?g|png|gif|heic|pdf|docx?|xlsx?|zip|7z|rar|gz|sqlite|db|mp4|mov)$")


def magic(b):
    """What a file is by its first bytes: Atari disk, song, or something personal."""
    if b[:2] == b"\x96\x02" and struct.unpack_from("<H", b, 4)[0] in (128, 256, 512):
        return "Atari disk"
    if (b[:3] == b"ID3" or b[:4] in (b"OggS", b"fLaC", b"MThd") or b[:17] == b"Extended Module: " or
            b[:4] == b"RIFF" and b[8:12] == b"WAVE" or
            b[1080:1084] in (b"M.K.", b"M!K!", b"FLT4", b"4CHN", b"6CHN", b"8CHN")):
        return "song"
    if (b[:3] == b"\xff\xd8\xff" or b[:8] == b"\x89PNG\r\n\x1a\n" or b[:5] == b"%PDF-" or
            b[:4] in (b"PK\3\4", b"GIF8") or b[:6] == b"7z\xbc\xaf'\x1c" or b[:3] == b"\x1f\x8b\x08" or
            b[:16] == b"SQLite format 3\0"):
        return "picture, document or archive"
    return None


class CannotCheck(Exception):
    pass


class Volume:
    """A FAT16 or FAT32 partition, read only. files: path -> (clusters, size, data)."""

    def __init__(self, image, name, start, sectors):
        self.image, self.name, self.start = image, name, start * SECTOR
        b = image[self.start:self.start + SECTOR]
        size, spc, reserved, fats, roots = struct.unpack_from("<HBHBH", b, 11)
        if b[510:512] != b"\x55\xaa" or size != SECTOR or not spc or not fats:
            raise CannotCheck(f"{name}: not a FAT partition this tool can read")
        self.wide = struct.unpack_from("<H", b, 22)[0] == 0
        fatsz = struct.unpack_from("<I", b, 36)[0] if self.wide else struct.unpack_from("<H", b, 22)[0]
        total = struct.unpack_from("<H", b, 19)[0] or struct.unpack_from("<I", b, 32)[0]
        root = self.start + (reserved + fats * fatsz) * SECTOR
        self.data, self.size = root + roots * 32, spc * SECTOR
        self.count = (total - reserved - fats * fatsz - roots // 16) // spc
        self.end = self.start + sectors * SECTOR
        if (not self.wide and self.count < 4085) or self.data + self.count * self.size > self.end:
            raise CannotCheck(f"{name}: FAT12 or damaged")
        n = self.count + 2
        fat = self.start + reserved * SECTOR
        table = image[fat:fat + n * (4 if self.wide else 2)]
        self.fat = [x & 0xFFFFFFF for x in struct.unpack(f"<{n}I", table)] if self.wide else \
            list(struct.unpack(f"<{n}H", table))
        self.files, self.owner, self.erased = {}, {}, []
        if self.wide:
            self.folder("", self.chain(struct.unpack_from("<I", b, 44)[0], "/"))
        else:
            self.entries("", image[root:self.data])

    def at(self, cluster):
        return self.data + (cluster - 2) * self.size

    def chain(self, c, path):
        out, last = [], 0xFFFFFF8 if self.wide else 0xFFF8
        while c < last:
            if not 2 <= c < self.count + 2 or c in self.owner:
                raise CannotCheck(f"{self.name}{path}: damaged FAT")
            self.owner[c] = path
            out.append(c)
            c = self.fat[c]
        return out

    def body(self, clusters):
        return b"".join(self.image[self.at(c):self.at(c) + self.size] for c in clusters)

    def folder(self, path, clusters):
        self.entries(path, self.body(clusters))

    def entries(self, path, raw):
        long = ""
        for i in range(0, len(raw), 32):
            e = raw[i:i + 32]
            if e[0] == 0:
                break
            if e[11] == 15:
                piece = (e[1:11] + e[14:26] + e[28:32]).decode("utf-16-le", "replace").split("\0")[0]
                long = piece.rstrip("\uffff") + ("" if e[0] & 0x40 else long)
                if e[0] == 0xE5:
                    self.erased.append(path + "/" + piece.rstrip("\uffff"))
                    long = ""
                continue
            short = e[:8].decode("latin-1").rstrip()
            ext = e[8:11].decode("latin-1").rstrip()
            if e[12] & 8:
                short = short.lower()
            if e[12] & 16:
                ext = ext.lower()
            name, long = long or short + ("." + ext if ext else ""), ""
            if e[0] == 0xE5:
                self.erased.append(path + "/?" + (short + ("." + ext if ext else ""))[1:])
                continue
            if e[11] & 8 or name in (".", ".."):
                continue
            full = (path + "/" + name).lstrip("/")
            first = struct.unpack_from("<H", e, 26)[0] | (struct.unpack_from("<H", e, 20)[0] << 16 if self.wide else 0)
            clusters = self.chain(first, "/" + full) if first else []
            if e[11] & 16:
                self.folder("/" + full, clusters)
            else:
                size = struct.unpack_from("<I", e, 28)[0]
                if size > len(clusters) * self.size:
                    raise CannotCheck(f"{self.name}/{full}: longer than its clusters")
                self.files[full] = (clusters, size, self.body(clusters)[:size])

    def free(self):
        return [c for c in range(2, self.count + 2) if c not in self.owner]


def volumes(image):
    if len(image) < SECTOR or image[510:512] != b"\x55\xaa":
        raise CannotCheck("no partition table")
    out = []
    for i in range(4):
        kind, start, size = image[450 + i * 16], *struct.unpack_from("<II", image, 454 + i * 16)
        if kind:
            if (start + size) * SECTOR > len(image):
                raise CannotCheck("a partition ends after the image")
            out.append(Volume(image, "CDEF"[i] + ":" if i < 2 else "EFI:", start, size))
    if [v.name for v in out] != ["C:", "D:", "EFI:"]:
        raise CannotCheck("expected C, D and the EFI partition")
    return out


def same_as_mtools(path, vols):
    """mtools reads the partitions too: both must see the same files, or one of them is wrong."""
    for v in vols:
        done = subprocess.run(["mdir", "-/", "-b", "-a", "-i", f"{path}@@{v.start}", "::"],
                              capture_output=True, env=dict(os.environ, MTOOLS_SKIP_CHECK="1"))
        theirs = {n[3:] for n in done.stdout.decode("utf-8", "replace").splitlines() if not n.endswith("/")}
        if done.returncode or {n.lower() for n in theirs} != {n.lower() for n in v.files}:
            raise CannotCheck(f"{v.name} mtools sees other files than this tool")


def read_private(path):
    try:
        lines = path.read_text().splitlines()
    except OSError:
        raise CannotCheck(f"no private list at {path}") from None
    out = collections.defaultdict(list)
    for n, line in enumerate(lines, 1):
        if line.strip() and not line.startswith("#"):
            kind, _, value = line.strip().partition(" ")
            if kind not in KINDS + ("salt",) or not value.strip():
                raise CannotCheck(f"{path} line {n}: not 'kind value'")
            out[kind].append(value.strip())
    if not out["salt"]:
        raise CannotCheck(f"{path}: no salt line")
    return out


def pub_of(seed):
    return Ed25519PrivateKey.from_private_bytes(seed).public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)


class Checker:
    def __init__(self, private, allow, update_pub=None):
        self.salt = private["salt"][0].encode()
        self.allow = allow
        for a in allow:
            if not a.get("reason") or "kind" not in a or not ("path" in a or "value" in a):
                raise CannotCheck("an exception without kind, reason, or path or value")
            # A word of a dictionary can be the same as a user's name. Nothing else of ours has exceptions,
            # and the name itself must not stand in the public list.
            if (a["kind"] in ("private key", "public SSH key", "name of a key file", "access token", "development mode") or
                    a["kind"].startswith("our ") and (a["kind"] != "our user" or "value" in a)):
                raise CannotCheck(f"this exception is not possible: {a['kind']}")
        self.finds = collections.OrderedDict()
        self.notes = []
        self.ours = []
        self.ssh_pubs, self.update_pub = set(), update_pub
        for blob in private["sshkey"]:
            raw = base64.b64decode(blob + "==")
            if raw[4:15] == b"ssh-ed25519" and len(raw) == 51:
                self.ssh_pubs.add(raw[-32:])
                self.ours.append(("our SSH key, public half", re.compile(re.escape(raw[-32:]))))
            self.ours.append(("our SSH key, public half", re.compile(re.escape(blob.encode()))))
        for kind in KINDS[:-1]:
            if not private[kind]:
                self.add(f"the private list has no '{kind}' line", "check not complete", b"")
            for value in private[kind]:
                if value == "-":
                    continue
                forms = {value.encode()}
                if kind == "mac":
                    forms |= {value.replace(":", "").encode(), value.replace(":", "-").encode()}
                if kind == "address" and re.fullmatch(r"[\d.]+", value):
                    forms.add(b"0x" + bytes(map(int, value.split("."))).hex().encode())
                flags = 0 if kind in ("user", "network") else re.I
                edge = rb"[\w]" if kind != "address" else rb"[\w.]"
                for form in forms:
                    after = edge if kind != "address" else rb"\w|\.\d"
                    before = rb"(?<!" + edge + rb")" if form[:1].isalnum() else b""
                    self.ours.append((f"our {kind}", re.compile(before + re.escape(form) + rb"(?!" + after + rb")", flags)))
                self.ours.append((f"our {kind}", re.compile(re.escape(value.encode("utf-16-le")), flags)))

    def tag(self, value):
        return hmac.new(self.salt, value, hashlib.sha256).hexdigest()[:8]

    def allowed(self, kind, path, value):
        for a in self.allow:
            if a["kind"] == kind and ("value" not in a or a["value"].encode() == value):
                # A place no file uses may hold an old copy of what its file may say.
                if path is None and "value" in a or path is not None and fnmatch.fnmatchcase(path, a.get("path", "*")):
                    return True
        return False

    def add(self, place, kind, value, line=None):
        row = self.finds.setdefault((kind, self.tag(value) if value else "-", place), [])
        row.append(line)

    def values(self, b):
        """(kind, value, offset) of everything in b that is not wanted, exceptions not yet applied."""
        mine = []
        for kind, rx in self.ours:
            for m in rx.finditer(b):
                mine.append((m.start(), m.end()))
                yield kind, m[0], m.start()
        for kind, rx in TEXT:
            for m in rx.finditer(b):
                if kind == "private address" and max(map(int, m[0].split(b"."))) > 255:
                    continue
                if not any(s < m.end() and m.start() < e for s, e in mine) or kind == "private key":
                    yield kind, m[0], m.start()
        for rx, base in ((HEX32, 16), (DEC32, 10)):
            for m in rx.finditer(b):
                n = [int(x, base) for x in re.split(rb"\s*,\s*", m[0])]
                for i in range(0, len(n) - 31, 32):
                    if max(n[i:i + 32]) < 256:
                        yield from self.key(bytes(n[i:i + 32]), m.start())
        for m in HEX64.finditer(b):
            yield from self.key(bytes.fromhex(m[0].decode()), m.start())
        for m in B64.finditer(b):
            yield from self.key(base64.b64decode(m[0]), m.start())

    def key(self, raw, offset):
        """32 bytes: the public half is worked out from them, so a private key shows itself."""
        if raw in self.ssh_pubs:
            yield "our SSH key, public half", raw, offset
        elif raw != self.update_pub and any(raw):
            pub = pub_of(raw)
            if pub == self.update_pub:
                yield "our update key, PRIVATE half", raw, offset
            elif pub in self.ssh_pubs:
                yield "our SSH key, PRIVATE half", raw, offset

    def contents(self, place, path, b, text=True):
        """One whole file. path is None for a deleted one."""
        what = magic(b)
        if what and not self.allowed(what, path, b""):
            self.add(place, what, b)
        if len(b) in (32, 64):
            for kind, value, _ in self.key(b[:32], 0):
                self.add(place, kind, value)
        for kind, value, offset in self.values(b) if text else ():
            if not self.allowed(kind, path, value):
                self.add(place, kind, value, b.count(b"\n", 0, offset) + 1)

    def name(self, place, path):
        last = path.rsplit("/", 1)[-1]
        last = last[:-2] if last.lower().endswith(".z") else last
        for kind, hit in (("name of a key file", KEY_NAMES.search(last)),
                          ("log", LOG_NAMES.search(path.removesuffix(".Z"))),
                          ("development mode", DEV_NAME.search(path.removesuffix(".Z"))),
                          ("accounts", ACCOUNTS.search(path.removesuffix(".Z"))),
                          ("personal file", OWN_NAMES.search(path)), ("Atari disk", ATARI.search(last)),
                          ("song", SONGS.search(last)), ("picture, document or archive", PAPERS.search(last))):
            if hit and not self.allowed(kind, path.removesuffix(".Z"), b""):
                self.add(place, kind, path.encode())
                return True
        return False

    def report(self, out):
        merged = collections.OrderedDict()
        for (kind, tag, place), lines in self.finds.items():
            drive, sep, rest = place.partition(":/")
            merged.setdefault((kind, tag, rest if sep else place), []).append((drive if sep else "", lines))
        for (kind, tag, rest), hits in merged.items():
            lines = sorted({n for n in hits[0][1] if n})
            where = " and ".join(d for d, _ in hits if d)
            print(f"FOUND  {kind:32} {where + ':/' if where else ''}{rest}"
                  + (f", line {', '.join(map(str, lines[:6]))}{' ...' if len(lines) > 6 else ''}" if lines else "")
                  + (f"  [{tag}]" if tag != "-" else ""), file=out)
        for n in self.notes:
            print("note   " + n, file=out)
        print(f"{len(merged)} finds. This image must not be published." if merged else
              "Nothing found.", file=out)


def unpack(b):
    """A .Z file's contents, or None if this isn't one."""
    if len(b) < 18:
        return None
    packed, size, kind = struct.unpack_from("<qqB", b)
    if not (17 < packed <= min(len(b), 1 << 26) and 0 < size < 1 << 26 and 1 <= kind <= 3 and packed <= size + 17):
        return None
    try:
        return expand(b[:packed])
    except (ValueError, IndexError, TypeError):
        return None


def stamp(vols):
    """(version, revision) as the image's own source and kernel say them."""
    said = set()
    for v in vols[:2]:
        b = v.files.get(VERSION_FILE, (0, 0, None))[2] or unpack(v.files.get(VERSION_FILE + ".Z", (0, 0, b""))[2])
        if not b:
            raise CannotCheck(f"{v.name} has no {VERSION_FILE}")
        version, rev = re.search(rb'calicos_ver\[16\]="([^"]*)"', b), re.search(rb'"KREV-([^"]*)"', b)
        if not version or not rev:
            raise CannotCheck(f"{v.name}/{VERSION_FILE} says no version or no commit")
        said.add((version[1].decode(), rev[1].decode()))
        if b"KREV-" + rev[1] not in v.files.get("Kernel.BIN.C", (0, 0, b""))[2]:
            raise CannotCheck(f"{v.name} the kernel is from another commit than its source")
    if len(said) != 1:
        raise CannotCheck("C and D say different versions")
    return said.pop()


def source_of(rev):
    """The files of that commit's src/, or None."""
    if not re.fullmatch(r"[0-9a-f]{7,40}", rev):
        return None
    done = subprocess.run(["git", "-C", str(ROOT), "archive", rev, "src"], capture_output=True)
    if done.returncode:
        return None
    with tarfile.open(fileobj=io.BytesIO(done.stdout)) as t:
        return {m.name[4:]: t.extractfile(m).read() for m in t if m.isfile()}


def pages(b, start, end):
    """The parts of b that aren't zero, in pieces of whole pages."""
    first = None
    for at in range(start, end, PAGE):
        empty = not any(b[at:min(at + PAGE, end)])
        if empty and first is not None:
            yield first, at
            first = None
        elif not empty and first is None:
            first = at
    if first is not None:
        yield first, end


def check(path, private=PRIVATE, allow=ALLOW, out=None, update_pub=None):
    """Returns the finds. Prints the list. update_pub: another public update key, for the tests."""
    out = out or sys.stdout
    private = read_private(Path(private))
    allow = json.loads(Path(allow).read_text())
    key = re.search(rb"upd_key\[32\]=\{([^}]*)\}", (ROOT / "src/System/Update/Update.HC").read_bytes())
    if not key:
        raise CannotCheck("no update key in src/System/Update/Update.HC")
    c = Checker(private, allow, update_pub or bytes(int(x, 16) for x in key[1].split(b",")))
    with open(path, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as image:
        vols = volumes(image)
        same_as_mtools(path, vols)
        version, rev = stamp(vols)
        print(f"{Path(path).name}: CalicOS {version}, commit {rev}", file=out)
        source = source_of(rev)
        if source is None:
            c.add("commit not in this repository, so files can't be compared with it", "check not complete", b"")
        done, licence = {}, False
        for v in vols:
            for name, (_, _, b) in v.files.items():
                place, plain = f"{v.name}/{name}", b
                if name.lower().endswith(".z"):
                    plain = done.get(b) or unpack(b)
                    if plain is None:
                        c.add(place, "packed file that can't be unpacked", b)
                        plain = b
                    done[b] = plain
                bare = name[:-2] if name.lower().endswith(".z") else name
                licence |= bare.rsplit("/", 1)[-1].upper().startswith("THIRD-PARTY")
                c.contents(place, bare, plain)
                known = source is None or v.name != "EFI:" and (source.get(bare) == plain or
                        bare == VERSION_FILE and source[bare].replace(b"KREV-dev", b"KREV-" + rev.encode()) == plain)
                if not c.name(place, name) and not known and not c.allowed("file not in the source", bare, b""):
                    c.add(place, "file not in the source", b)
            for name in v.erased:
                if KEY_NAMES.search(name.rsplit("/", 1)[-1].replace("?", "K")):
                    c.add(f"{v.name}{name} (deleted)", "name of a key file", name.encode())
            left = whole(c, v, image)
            c.notes.append(f"{v.name} {left * v.size / 1e6:.1f} MB of old contents in space no file uses")
        if not licence:
            c.add("the whole image", "THIRD-PARTY.md is missing", b"")
        raw(c, vols, image)
    c.report(out)
    return c.finds


def whole(c, v, image):
    """Deleted files that start where a cluster starts. Returns how many free clusters are not empty."""
    free, left, seen = v.free(), 0, set()
    index = {n: i for i, n in enumerate(free)}
    for n in free:
        at = v.at(n)
        head = image[at:at + v.size]
        if not any(head):
            continue
        left += 1
        place = f"{v.name}/ space no file uses, cluster {n}"
        if any(head[:32]) and not any(head[32:]) or any(head[32:64]) and not any(head[64:]):
            for kind, value, _ in c.key(head[:32], 0):
                c.add(place, kind, value)
        what = magic(head)
        if what:
            c.add(place, what, head)
        packed = struct.unpack_from("<q", head)[0]
        if not 17 < packed < 1 << 26 or head[16] not in (1, 2, 3):
            continue
        # In one piece on the disk, or around clusters that other files use.
        need = (packed + v.size - 1) // v.size
        for b in {image[at:at + packed], v.body(free[index[n]:index[n] + need])[:packed]}:
            digest = hashlib.sha256(b).digest()
            plain = None if digest in seen else unpack(b)
            seen.add(digest)
            if plain:
                c.contents(place + ", packed", None, plain)
    return left


def raw(c, vols, image):
    """Every byte outside the files."""
    spots, edge = [], 0
    for v in vols:
        spots += [(edge, v.start, "outside the partitions"), (v.start, v.data, f"{v.name} file tables"),
                  (v.at(v.count + 2), v.end, f"{v.name} after the last cluster")]
        edge = v.end
        ends = {}
        folders = {n: p for n, p in v.owner.items() if p.lstrip("/") not in v.files}
        for name, (clusters, size, _) in v.files.items():
            for i, n in enumerate(clusters):
                ends[n] = (name, min(max(size - i * v.size, 0), v.size))
        run = None
        for n in range(2, v.count + 3):
            isfree = n < v.count + 2 and n not in v.owner
            if isfree and run is None:
                run = n
            elif not isfree and run is not None:
                spots.append((v.at(run), v.at(n), (v, run)))
                run = None
            if n in folders:
                spots.append((v.at(n), v.at(n + 1), f"{v.name}{folders[n]} (the folder's list of names)"))
            elif n in ends and ends[n][1] < v.size:
                spots.append((v.at(n) + ends[n][1], v.at(n + 1), f"{v.name}/{ends[n][0]} (after its end)"))
    spots.append((edge, len(image), "outside the partitions"))
    for start, end, place in spots:
        for a, z in pages(image, start, end):
            b = image[a:z]
            for kind, value, offset in c.values(b):
                if c.allowed(kind, None, value):
                    continue
                spot = place
                if isinstance(place, tuple):
                    v = place[0]
                    spot = f"{v.name}/ space no file uses, cluster {(a + offset - v.data) // v.size + 2}"
                c.add(spot, kind, value)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("image", type=Path)
    p.add_argument("--private", type=Path, default=PRIVATE)
    a = p.parse_args()
    try:
        sys.exit(1 if check(a.image, a.private) else 0)
    except (CannotCheck, OSError, ValueError, struct.error) as e:
        print(f"the check could not be done: {e}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()

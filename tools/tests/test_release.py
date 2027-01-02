"""tools/release_check.py and tools/make_release.py.

  python3 -m unittest tools.tests.test_release                      the quick tests
  RELEASE_IMAGE=build/calicos-REV.raw python3 -m unittest ...       and the search, about 2 minutes

The search plants one of each kind in a copy of the image: in files, packed files, deleted files,
the end of a cluster and between the partitions. All keys, names and addresses are made up here.
"""
import base64
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, NoEncryption, PrivateFormat, PublicFormat

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import make_release  # noqa: E402
import release_check  # noqa: E402
from calicos_compress import compress  # noqa: E402

IMAGE = os.environ.get("RELEASE_IMAGE")


def pair():
    k = Ed25519PrivateKey.generate()
    return (k.private_bytes(Encoding.Raw, PrivateFormat.Raw, NoEncryption()),
            k.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw))


def array(b):
    return ",".join("0x%02X" % x for x in b).encode()


class Quick(unittest.TestCase):
    def test_no_exceptions_for_secrets(self):
        private = {k: ["-"] for k in release_check.KINDS} | {"salt": ["x"], "sshkey": []}
        for kind in ("private key", "development mode", "our address", "our update key, PRIVATE half"):
            with self.assertRaises(release_check.CannotCheck):
                release_check.Checker(private, [dict(kind=kind, path="*", reason="x")])
        with self.assertRaises(release_check.CannotCheck):
            release_check.Checker(private, [dict(kind="log", path="*")])
        release_check.Checker(private, json.loads(release_check.ALLOW.read_text()))

    def test_development_mode(self):
        """The switch is found by its name whatever is in it, by its line wherever it is, and CalicOS looks for that line."""
        private = {k: ["-"] for k in release_check.KINDS} | {"salt": ["x"], "sshkey": []}
        c = release_check.Checker(private, json.loads(release_check.ALLOW.read_text()))
        for path in ("etc/Developer.TXT", "ETC/DEVELOPER.TXT", "etc/Developer.TXT.Z", "etc/users.txt", "etc/secrets.bak", "Accounts.TXT"):
            self.assertTrue(c.name("C:/" + path, path), path)
        self.assertFalse(c.name("C:/etc/Settings.TXT", "etc/Settings.TXT"))
        source = (release_check.ROOT / "src/System/Accounts/DevMode.HC").read_text()
        line = source.split('#define DEV_LINE\t"')[1].split("\\n")[0].replace("%s", "on").encode()
        self.assertIn('#define DEV_FILE\t"::/etc/Developer.TXT"', source)
        c.contents("C:/x", "x", line)
        c.contents("C: deleted", None, line)
        self.assertEqual({p for k, _, p in c.finds if k == "development mode"}, {"C:/etc/Developer.TXT", "C:/ETC/DEVELOPER.TXT",
                         "C:/etc/Developer.TXT.Z", "C:/x", "C: deleted"})
        c = release_check.Checker(private, [])
        for f in (release_check.ROOT / "src").rglob("*"):   # Nothing of our own looks like the switch
            if f.is_file():
                self.assertNotIn(b"development mode 1: on", f.read_bytes(), f)

    def test_change_log(self):
        text = "# Changelog\n\n## 0.1.50\nno\n\n## 0.1.5, today\nNew: a cat\n\nKnown problems: none\n\n## 0.1.4\nold\n"
        self.assertEqual(make_release.changes(text, "0.1.5"), "New: a cat\n\nKnown problems: none")
        for version in ("0.1.4", "0.1.6"):      # no known problems, no part
            with self.assertRaises(make_release.Refused):
                make_release.changes(text, version)

    def test_versions(self):
        text = ("## What each version was tested on\n\n| Version, build | Date | QEMU | HP |\n|---|---|---|---|\n"
                "| 0.1.5, abcdef0 | 1 Jan | Passed | %s |\n| 0.1.6, build 2 (abcdef0) | 1 Jan | Passed | Passed |\n")
        good = text % "Passed. By hand too"
        self.assertEqual(make_release.tested(good, "0.1.5", "abcdef0")[1], ("HP", "Passed. By hand too"))
        for t, version, rev in ((good, "0.1.5", "1234567"), (good, "0.1.6", "abcdef0"), (good, "0.1.7", "abcdef0"),
                                (text % "Part", "0.1.5", "abcdef0"), (text % "Not tested", "0.1.5", "abcdef0")):
            with self.assertRaises(make_release.Refused):
                make_release.tested(t, version, rev)

    def test_pack(self):
        with tempfile.TemporaryDirectory() as d:
            image = Path(d) / "x.raw"
            image.write_bytes(b"abc" + bytes(100000))
            archive, total = make_release.pack(image, Path(d), "0.1.5")
            subprocess.run(["sha256sum", "-c", "--quiet", archive.name + ".sha256"], cwd=d, check=True)
            self.assertEqual(subprocess.run(["xz", "-dc", archive], capture_output=True).stdout, image.read_bytes())
            text = make_release.page("0.1.5", "a" * 40, "log", [("HP", "Passed")], archive, total, 100003)
            for part in (total, "a" * 40, "Rufus", "Etcher", "dd of=", "erases everything"):
                self.assertIn(part, text)


@unittest.skipUnless(IMAGE, "RELEASE_IMAGE names no image")
class Planted(unittest.TestCase):
    # release_check takes the source from git: which files an image may have
    @unittest.skipUnless((Path(__file__).resolve().parents[2] / ".git").exists(), "needs the git tree")
    def test_each_kind(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get("RELEASE_TMP")) as d:
            self.plant(Path(d))

    def plant(self, d):
        image = d / "x.raw"
        shutil.copy(IMAGE, image)
        with open(image, "rb") as f:
            starts = [struct.unpack_from("<I", f.read(512), 454 + 16 * i)[0] * 512 if not f.seek(0) else 0
                      for i in range(3)]
        host, host_pub = pair()
        login, login_pub = pair()
        update, update_pub = pair()
        blob = lambda pub: base64.b64encode(struct.pack(">I11sI", 11, b"ssh-ed25519", 32) + pub).decode()
        private = d / "private.txt"
        private.write_text("salt 1234\nuser quillfeather\nhost marmaladebox\naddress 10.9.8.7\nmac 02:aa:bb:cc:dd:ee\n"
                           "network Purple Teapot\nemail quill@feather.example\n"
                           f"sshkey {blob(host_pub)}\nsshkey {blob(login_pub)}\n")
        keys = b"U8 ssh_host_seed[32]={%s};\nU8 ssh_auth_keys[32]={%s};\n" % (array(host), array(login_pub))
        plain = {
            "pem": (b"-----BEGIN OPENSSH PRIVATE KEY-----\n", "private key"),
            "pub": (b"ssh-ed25519 " + blob(pair()[1]).encode(), "public SSH key"),
            "ourpub": (b"key " + blob(host_pub).encode(), "our SSH key, public half"),
            "seed": (update, "our update key, PRIVATE half"),
            "hex": (b"k=" + login.hex().encode(), "our SSH key, PRIVATE half"),
            "pass": (b"password = hunter22\n", "password"),
            "token": (b"ghp_" + b"a1B2" * 9, "access token"),
            "ssid": (b"SSID: SomeHome5G\n", "network name"),
            "wifi": (b"join Purple Teapot now", "our network"),
            "lan": (b"at 192.168.7.44 ", "private address"),
            "addr": (b"server 10.9.8.7:80", "our address"),
            "addrhex": (b"ip=0x0A090807;", "our address"),
            "mac": (b"card 02AABBCCDDEE", "our mac"),
            "mail": (b"to somebody@example.org", "e-mail address"),
            "ourmail": (b"to quill@feather.example", "our email"),
            "user": (b"/home/quillfeather/x", "our user"),
            "user16": ("quillfeather".encode("utf-16-le"), "our user"),
            "host": (b"on MarmaladeBox", "our host"),
            "boot": (b"CalicOS boot log, mode 1, 2 CPU(s)", "log"),
            "atari": (b"\x96\x02\x80\x16\x80\0" + bytes(400), "Atari disk"),
            "tune": (bytes(1080) + b"M.K." + bytes(600), "song"),
            "photo": (b"\xff\xd8\xff\xe0" + bytes(300), "picture, document or archive"),
        }
        names = {"Temp/Keys.HC": "name of a key file", "Temp/id_ed25519": "name of a key file", "Temp/x.log": "log",
                 "Temp/game.atr": "Atari disk", "Temp/tune.mod": "song", "Temp/letter.pdf": "picture, document or archive",
                 "Temp/odd.txt": "file not in the source", "Users/me.txt": "personal file",
                 "etc/Developer.TXT": "development mode", "etc/users.bak": "accounts"}

        def mt(cmd, part, *args):
            subprocess.run([cmd, "-i", f"{image}@@{starts[part]}", *map(str, args)], check=True, capture_output=True,
                           env=dict(os.environ, MTOOLS_SKIP_CHECK="1"))

        want = set()
        mt("mmd", 0, "::/Users")
        subprocess.run(["mmd", "-D", "s", "-i", f"{image}@@{starts[0]}", "::/etc"], capture_output=True)
        for name, kind in names.items():
            (d / "n").write_bytes(b"nothing here")
            mt("mcopy", 0, d / "n", "::/" + name)
            want.add((kind, "C:/" + name))
        # The same contents as a file, packed, and as deleted files. Deleting comes last, so that
        # no later file is written over them.
        gone = []
        for name, (b, kind) in plain.items():
            (d / "p").write_bytes(b)
            (d / "z").write_bytes(compress(b))
            for part in (0, 1):
                mt("mcopy", part, d / "p", f"::/p-{name}.TXT")
                mt("mcopy", part, d / "z", f"::/z-{name}.TXT.Z")
            want |= {(kind, f"C:/p-{name}.TXT"), (kind, f"C:/z-{name}.TXT.Z")}
            gone += [(kind, f"p-{name}.TXT"), (kind, f"z-{name}.TXT.Z")]
        (d / "z").write_bytes(compress(keys))
        for part in (0, 1):
            mt("mcopy", part, d / "z", "::/k.TXT.Z")
        for kind in ("private key", "public SSH key", "our SSH key, PRIVATE half", "our SSH key, public half"):
            want.add((kind, "C:/k.TXT.Z"))
            gone.append((kind, "k.TXT.Z"))
        mt("mcopy", 1, d / "n", "::/Temp-Keys.HC")
        mt("mcopy", 1, d / "n", "::/Keys.HC")
        clusters = {}
        with open(image, "rb") as f:
            v = release_check.volumes(f.read())[1]
        for _, name in gone:
            clusters[name] = v.files[name][0][0]
        for name in clusters:
            mt("mdel", 1, "::/" + name)
        mt("mdel", 1, "::/Keys.HC")
        with open(image, "r+b") as f:
            f.seek(v.at(v.files["Temp-Keys.HC"][0][0]) + 700)       # behind the end of a short file
            f.write(b"password=behindtheend")
            f.seek(starts[0] - 512 * 10)
            f.write(b"password=beforethepartitions")

        out = io.StringIO()
        finds = release_check.check(image, private, out=out, update_pub=update_pub)
        got = {(kind, place) for kind, _, place in finds}
        for kind, name in gone:
            n = clusters[name]
            self.assertTrue(any(k == kind and p.startswith("D:/ space no file uses, cluster ")
                                and int(p.split("cluster ")[1].split(",")[0]) in (n, n + 1) for k, p in got),
                            f"deleted {name}: {kind}")
        for row in sorted(want):
            self.assertIn(row, got)
        self.assertIn(("password", "D:/Temp-Keys.HC (after its end)"), got)
        self.assertIn(("password", "outside the partitions"), got)
        self.assertTrue(any(k == "name of a key file" and p.startswith("D:") and "deleted" in p for k, p in got), got)
        for secret in (b"hunter22", b"192.168.7.44", b"quillfeather", b"Teapot", login.hex().encode(), array(host)):
            self.assertNotIn(secret, out.getvalue().encode())


if __name__ == "__main__":
    unittest.main()

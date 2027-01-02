"""The closed boxes (bubblewrap): no network, no home folder, no keys. Only the standard library."""
import os
from pathlib import Path

BWRAP = "/usr/bin/bwrap"
ETC = ("ld.so.cache", "ld.so.conf", "ld.so.conf.d", "localtime", "nsswitch.conf", "ssh")
# What a box sees as /etc/passwd: no names of this computer.
PASSWD = "helper:x:{uid}:{gid}::/tmp/home:/bin/sh\n"


def command(scratch, argv, ro=(), rw=(), kvm=False, cwd="/tmp"):
    """The command line of a box that runs argv. ro and rw: (path here, path inside). `scratch` is a folder of
    ours for the made-up /etc files; it is not visible inside."""
    scratch = Path(scratch)
    (scratch / "passwd").write_text(PASSWD.format(uid=os.getuid(), gid=os.getgid()))
    (scratch / "hosts").write_text("127.0.0.1 localhost\n::1 localhost\n")
    cmd = [BWRAP, "--unshare-all", "--die-with-parent", "--new-session", "--clearenv",
           "--setenv", "PATH", "/usr/bin", "--setenv", "HOME", "/tmp/home", "--setenv", "LANG", "C.UTF-8",
           "--ro-bind", "/usr", "/usr", "--symlink", "usr/bin", "/bin", "--symlink", "usr/bin", "/sbin",
           "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib", "/lib64", "--proc", "/proc", "--dev", "/dev",
           "--tmpfs", "/tmp", "--dir", "/tmp/home",
           "--ro-bind", str(scratch / "passwd"), "/etc/passwd", "--ro-bind", str(scratch / "hosts"), "/etc/hosts"]
    for name in ETC:
        cmd += ["--ro-bind-try", f"/etc/{name}", f"/etc/{name}"]
    if kvm:
        cmd += ["--dev-bind", "/dev/kvm", "/dev/kvm"]
    for source, inside in ro:
        cmd += ["--ro-bind", str(source), str(inside)]
    for source, inside in rw:
        cmd += ["--bind", str(source), str(inside)]
    return cmd + ["--chdir", str(cwd), "--", *map(str, argv)]

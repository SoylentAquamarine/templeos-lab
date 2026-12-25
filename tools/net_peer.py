#!/usr/bin/env python3
"""TempleNet: a small Alpine Linux VM for TempleOS to talk to, on a private virtual network.

  net_peer.py build            download Alpine, check it, install the VM (needs the internet)
  net_peer.py start | stop
  net_peer.py run 'command'    run a command inside it and print the result

Runs on the Arch laptop. The private network is VirtualBox's internal network "temple-test". Only
VMs plugged into it can use it: not the laptop, the home network or the internet.

TempleNet is 10.77.0.1. It gives out addresses (DHCP), answers names (DNS: test.temple) and serves
one plain web page. The internet is connected only while "build" installs it, before it ever
shares a network with TempleOS. Root has no password: the only way in is its serial console, a
socket file that only this laptop user can open.
"""
import hashlib, os, re, socket, subprocess, sys, time, urllib.request

VM, NET = 'TempleNet', 'temple-test'
HOME = os.path.expanduser('~/Projects/templeos'); SOCK = f'{HOME}/vm/templenet.sock'; DISK = f'{HOME}/vm/{VM}/{VM}.vdi'
ISO = 'alpine-virt-3.25.1-x86_64.iso'
URL = 'https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/x86_64/' + ISO
SHA = '898a1dbca84095f8d154feb34c190d2e7d0c158057bf4013b41b666212d57352'


def vb(*a, ok=False):
    r = subprocess.run(['VBoxManage', *a], capture_output=True, text=True)
    if r.returncode and not ok: sys.exit(f'VBoxManage {" ".join(a)}\n{r.stderr}')
    return r.stdout


class Console:
    """The VM's serial console."""
    def __init__(self, wait=30):
        for _ in range(wait):
            try: self.s = socket.socket(socket.AF_UNIX); self.s.connect(SOCK); break
            except OSError: time.sleep(1)
        else: sys.exit('No console. Is TempleNet running?')
        self.buf = ''

    @staticmethod
    def text(d):
        """Plain text only: no carriage returns, no cursor and colour codes."""
        return re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', d.decode(errors='replace').replace('\r', ''))

    def until(self, pat, secs):
        end = time.time() + secs
        while time.time() < end:
            m = re.search(pat, self.buf)
            if m: got = self.buf[:m.end()]; self.buf = self.buf[m.end():]; return got, m
            self.s.settimeout(max(.1, end - time.time()))
            try: d = self.s.recv(65536)
            except TimeoutError: break
            if not d: break
            self.buf += self.text(d)
        sys.exit(f'Waited {secs} s for {pat!r}. Last output:\n{self.buf[-1500:]}')

    def drain(self):
        """Read until it has been quiet for a second. Typing while it is still printing loses keys."""
        got = ''; self.s.settimeout(1)
        try:
            while d := self.s.recv(65536): got += d.decode(errors='replace')
        except TimeoutError: pass
        self.buf = ''; return self.text(got.encode())

    def login(self, secs=90):
        end = time.time() + secs; key = b'\n'
        while time.time() < end:
            self.s.settimeout(5)
            try: self.s.sendall(key)
            except TimeoutError: pass
            t = self.drain(); key = b'\n'
            if re.search(r'login: *$', t): key = b'root\n'
            elif re.search(r'(# *|@@UP\n)$', t): self.run('stty -echo; PS1=; unset HISTFILE'); return self
            elif not t: key = b"echo '@@'UP\n"      # silent: maybe a shell left open by an interrupted run
        sys.exit(f'No login prompt. Last output:\n{t[-1500:]}')

    def run(self, cmd, secs=60):
        """The finish mark is split when sent, so an echo of the command can't be mistaken for it."""
        self.s.sendall(f"{cmd}\necho '@@'DONE $?\n".encode())
        got, m = self.until(r'@@DONE (\d+)\n', secs)
        return got[:m.start()] if got.startswith('@@') else got[:got.rindex('@@DONE')], int(m[1])

    def must(self, cmd, secs=60):
        out, rc = self.run(cmd, secs)
        if rc: sys.exit(f'Failed inside the VM: {cmd}\n{out[-1500:]}')
        return out


def start():
    if f'"{VM}"' not in vb('list', 'runningvms'):
        if os.path.exists(SOCK): os.remove(SOCK)
        vb('startvm', VM, '--type', 'headless')


def boot():
    """Start it and only listen until it is ready. Unread output, or a key press at the boot menu, can stall it."""
    if f'"{VM}"' in vb('list', 'runningvms'): return
    start(); Console().until(r'login: ', 90)


def stop():
    if f'"{VM}"' in vb('list', 'runningvms'):
        vb('controlvm', VM, 'acpipowerbutton')
        for _ in range(20):
            time.sleep(1)
            if f'"{VM}"' not in vb('list', 'runningvms'): return
        vb('controlvm', VM, 'poweroff')
        time.sleep(2)


ANSWERS = '''KEYMAPOPTS="us us"
HOSTNAMEOPTS="templenet"
DEVDOPTS=mdev
INTERFACESOPTS="auto lo
iface lo inet loopback

auto eth0
iface eth0 inet dhcp
"
TIMEZONEOPTS="UTC"
PROXYOPTS=none
APKREPOSOPTS="-1"
USEROPTS=none
SSHDOPTS=none
NTPOPTS=none
DISKOPTS="-m sys /dev/sda"
LBUOPTS=none
APKCACHEOPTS=none
'''
FILES = {
    '/etc/network/interfaces': 'auto lo\niface lo inet loopback\n\nauto eth0\niface eth0 inet static\n\taddress 10.77.0.1/24\n',
    '/etc/dnsmasq.conf': ('# Only the private test network. No other name server is ever asked.\ninterface=eth0\nbind-interfaces\nno-resolv\nno-hosts\n'
                          'local=/temple/\naddress=/test.temple/10.77.0.1\ndhcp-authoritative\ndhcp-range=10.77.0.50,10.77.0.99,255.255.255.0,1h\nlog-dhcp\nlog-queries\n'),
    '/var/www/index.html': '<html><body>Hello from TempleNet.</body></html>\n',
    '/etc/local.d/web.start': '#!/bin/sh\nhttpd -p 10.77.0.1:80 -h /var/www\n',
}

# The boot menu must not use the serial port, where it can hang
NO_MENU = "ROOT sed -i -e 's/^serial_port=.*/serial_port=/' -e 's/^timeout=.*/timeout=1/' /etc/update-extlinux.conf; ROOT update-extlinux 2>&1"


def build():
    if f'"{VM}"' in vb('list', 'vms'): sys.exit(f'{VM} already exists.')
    iso = f'{HOME}/{ISO}'
    if not os.path.exists(iso): urllib.request.urlretrieve(URL, iso)
    if hashlib.sha256(open(iso, 'rb').read()).hexdigest() != SHA: sys.exit('The download does not match its checksum. Stopped.')
    print('Alpine downloaded, checksum right')
    vb('createvm', '--name', VM, '--ostype', 'Linux_64', '--register', '--basefolder', f'{HOME}/vm')
    vb('modifyvm', VM, '--memory', '256', '--cpus', '1', '--vram', '9', '--graphicscontroller', 'vmsvga', '--audio-enabled', 'off', '--usb-ohci', 'off', '--rtc-use-utc', 'on',
       '--nic1', 'nat', '--nic-type1', 'virtio', '--uart1', '0x3F8', '4', '--uart-mode1', 'server', SOCK, '--boot1', 'disk', '--boot2', 'dvd')
    vb('createmedium', 'disk', '--filename', DISK, '--size', '1024')
    vb('storagectl', VM, '--name', 'SATA', '--add', 'sata', '--portcount', '2')
    vb('storageattach', VM, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'hdd', '--medium', DISK)
    vb('storageattach', VM, '--storagectl', 'SATA', '--port', '1', '--device', '0', '--type', 'dvddrive', '--medium', iso)
    start(); c = Console().login(); print('Installer started')
    c.must(f"cat > /tmp/answers <<'EOF'\n{ANSWERS}EOF")
    c.must('export ERASE_DISKS=/dev/sda; setup-alpine -e -f /tmp/answers > /tmp/setup.log 2>&1 || { tail -30 /tmp/setup.log; false; }', 200); print('Alpine installed')
    c.must('mount /dev/sda3 /mnt && mount /dev/sda1 /mnt/boot && mount -t proc proc /mnt/proc && mount -o bind /dev /mnt/dev')
    c.must('chroot /mnt apk add dnsmasq tcpdump python3 busybox-extras 2>&1', 120); print('Test tools installed')
    for path, text in FILES.items(): c.must(f"mkdir -p /mnt{os.path.dirname(path)}; cat > /mnt{path} <<'EOF'\n{text}EOF")
    c.must('chmod +x /mnt/etc/local.d/web.start; chroot /mnt rc-update add dnsmasq default; chroot /mnt rc-update add local default; : > /mnt/etc/resolv.conf; grep -q ^ttyS0 /mnt/etc/inittab')
    c.must(NO_MENU.replace('ROOT', 'chroot /mnt'))
    c.s.sendall(b'sync; umount /mnt/dev /mnt/proc /mnt/boot /mnt; poweroff\n')
    for _ in range(30):
        time.sleep(1)
        if f'"{VM}"' not in vb('list', 'runningvms'): break
    else: stop()
    time.sleep(2)
    vb('storageattach', VM, '--storagectl', 'SATA', '--port', '1', '--device', '0', '--type', 'dvddrive', '--medium', 'emptydrive')
    vb('modifyvm', VM, '--nic1', 'intnet', '--intnet1', NET)
    vb('snapshot', VM, 'take', 'installed'); print('Moved to the private network; clean snapshot saved')


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'build': build()
    elif cmd == 'start': boot()
    elif cmd == 'stop': stop()
    elif cmd == 'run': c = Console().login(); out, rc = c.run(sys.argv[2]); c.s.sendall(b'exit\n'); time.sleep(.5); print(out, end=''); sys.exit(rc)
    else: sys.exit(__doc__)

#!/usr/bin/env python3
"""Run third-party TempleOS programs in the VM and screenshot each one.

  run_programs.py SNAPSHOT DISC.ISO OUT_DIR [program ...]

Every program starts from the same saved state: SNAPSHOT booted to the command line,
with DISC.ISO in drive T. The VM has no network. The VM is put back to SNAPSHOT at the end.
The program list is programs.json, next to this script.
"""
import json, os, subprocess, sys, time

VM = os.environ.get("TOS_VM", "TempleOS")
SETUP = os.environ.get("TOS_SETUP")   # a command to run once after start-up, such as loading drivers
snap, iso, out = sys.argv[1], os.path.abspath(sys.argv[2]), os.path.abspath(sys.argv[3])
here = os.path.dirname(os.path.abspath(__file__))
programs = json.load(open(os.path.join(here, "programs.json")))
only = sys.argv[4:]
ready = "ready-" + snap
KEYS = {"ENTER": "1c 9c", "ESC": "01 81", "SPACE": "39 b9", "LEFT": "e0 4b e0 cb",
        "RIGHT": "e0 4d e0 cd", "UP": "e0 48 e0 c8", "DOWN": "e0 50 e0 d0"}


def vbox(*a, check=True):
    r = subprocess.run(["VBoxManage", *a], capture_output=True, text=True)
    if check and r.returncode:
        raise SystemExit(f"VBoxManage {' '.join(a)}\n{r.stderr}")
    return r.stdout


def state():
    for line in vbox("showvminfo", VM, "--machinereadable").splitlines():
        if line.startswith("VMState="):
            return line.split('"')[1]


def off():
    if state() not in ("poweroff", "saved", "aborted", "aborted-saved"):
        vbox("controlvm", VM, "poweroff", check=False)
    for _ in range(20):
        if state() in ("poweroff", "saved", "aborted", "aborted-saved"):
            time.sleep(1.5)
            return
        time.sleep(0.5)


def key(name):
    vbox("controlvm", VM, "keyboardputscancode", *KEYS[name].split())
    time.sleep(0.4)


def line(text):
    vbox("controlvm", VM, "keyboardputstring", text)
    time.sleep(0.6)
    key("ENTER")
    time.sleep(0.8)


def shot(name):
    vbox("controlvm", VM, "screenshotpng", os.path.join(out, name + ".png"), check=False)


os.makedirs(out, exist_ok=True)
off()
if f'"{ready}"' not in vbox("snapshot", VM, "list", "--machinereadable"):
    vbox("snapshot", VM, "restore", snap)
    vbox("storageattach", VM, "--storagectl", "IDE", "--port", "1", "--device", "0",
         "--type", "dvddrive", "--medium", iso)
    vbox("startvm", VM, "--type", "headless")
    time.sleep(7)
    vbox("controlvm", VM, "keyboardputstring", "1")
    time.sleep(18)
    vbox("controlvm", VM, "keyboardputstring", "n")
    time.sleep(4)
    if SETUP:
        line(SETUP)
        time.sleep(8)
    line('DocClear;Dir("T:/");')
    shot("_ready")
    vbox("snapshot", VM, "take", ready, "--live")
    off()

results = {}
for name, p in programs.items():
    if only and name not in only:
        continue
    vbox("snapshot", VM, "restore", ready)
    vbox("startvm", VM, "--type", "headless")
    time.sleep(3)
    line("DocClear;")
    for step in p["steps"]:
        if isinstance(step, (int, float)):
            time.sleep(step)
        elif step.startswith("key:"):
            key(step[4:])
        elif step.startswith("shot:"):
            shot(f"{name}-{step[5:]}")
        else:
            line(step)
    shot(name)
    results[name] = state()
    print(name, results[name], flush=True)
    off()

vbox("snapshot", VM, "restore", snap)
json.dump(results, open(os.path.join(out, "vm-state.json"), "w"), indent=1)
print("done", flush=True)

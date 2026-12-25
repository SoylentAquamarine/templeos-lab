#!/usr/bin/env bash
# Play tones in the TempleDrivers VM, record what the emulated sound card puts out, and measure it.
#   sound-test.sh [ac97|sb16]
# Runs on the Arch laptop. Copy drivers/ to ~/drivers-src and settings/ to ~/settings-src first. Needs PipeWire, and NumPy in ~/.ai-jobs/site-python.
cd ~/Projects/templeos || exit 1
V=TempleDrivers; CARD=${1:-ac97}; OUT=sound-test; mkdir -p $OUT; rm -f $OUT/*
if [ -d ~/drivers-src ]; then rm -rf drvdisc; mkdir drvdisc; cp -r ~/drivers-src drvdisc/Drivers; cp -r ~/settings-src drvdisc/Settings; cp -r ~/help-src drvdisc/Help; python3 redsea_iso.py build drivers.iso drvdisc; fi
systemctl --user stop temple-drivers-gui 2>/dev/null
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
VBoxManage storageattach $V --storagectl IDE --port 1 --device 0 --type dvddrive --medium $PWD/drivers.iso
VBoxManage modifyvm $V --audio-driver pulse --audio-controller $CARD --audio-enabled on --audio-out on || exit 1
VBoxManage startvm $V --type headless | tail -1; sleep 6
VBoxManage controlvm $V keyboardputstring 1; sleep 16; VBoxManage controlvm $V keyboardputstring n; sleep 3
k(){ VBoxManage controlvm $V keyboardputstring "$1"; sleep .6; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep "$2"; }
rec(){ timeout "$2" parecord -d auto_null.monitor --rate=44100 --channels=2 --format=s16le --file-format=wav $OUT/"$1".wav; }
k 'Adam("#include \"T:/Drivers/MakeDrivers\";");' 6
k 'DocClear;HwRep;' 2
rec silence 3
k 'I64 a=SoundTone(440.0);' 1;            rec sine440 6
k 'I64 b=SoundTone(660.0);' 1;            rec two-tones 6
k 'SoundOff;SoundTone(1000.0,SND_SQUARE,40);' 1; rec square1000 4
k 'SoundOff;SoundTone(440.0);' 1
k 'I64 Fib(I64 n){if(n<2)return n;return Fib(n-1)+Fib(n-2);}' 1
VBoxManage controlvm $V keyboardputstring 'Fib(45);'; sleep .5; (sleep 1; VBoxManage controlvm $V keyboardputscancode 1c 9c) & rec under-load 8; wait
k 'SoundOff;"blocks %d\n",sound_blks;' 3; rec after 3
VBoxManage controlvm $V screenshotpng $OUT/screen.png
~/.ai-jobs/site-python/bin/python - <<'E'
import wave, numpy as np
want = {'silence': [], 'sine440': [440], 'two-tones': [440, 660], 'square1000': [1000], 'under-load': [440], 'after': []}
for name, freqs in want.items():
    w = wave.open(f'sound-test/{name}.wav'); a = np.frombuffer(w.readframes(w.getnframes()), '<i2').reshape(-1, 2).astype(float); r = w.getframerate()
    a = a[r // 2:]; m = a.mean(1); peak = np.abs(a).max()
    if not freqs: print(f'{name:11} {"PASS" if peak < 40 else "FAIL"} peak {peak:.0f}'); continue
    f = np.abs(np.fft.rfft(m * np.hanning(len(m)))); hz = np.fft.rfftfreq(len(m), 1 / r); top = []; g = f.copy()
    for _ in freqs: i = g.argmax(); top.append(hz[i]); g[abs(hz - hz[i]) < 20] = 0
    # a dropout shows as a quiet stretch: compare the loudness of 10 ms pieces
    n = r // 100; p = np.sqrt((m[:len(m) // n * n].reshape(-1, n) ** 2).mean(1)); low = p.min() / np.median(p)
    ok = all(min(abs(t - x) for t in top) < 1 for x in freqs) and low > .5
    print(f'{name:11} {"PASS" if ok else "FAIL"} found {[round(float(t), 1) for t in sorted(top)]} Hz, wanted {freqs}, peak {peak:.0f}, quietest 10 ms {low:.0%}, left=right {np.abs(a[:,0]-a[:,1]).max() < 3}')
E

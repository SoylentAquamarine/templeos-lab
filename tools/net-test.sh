#!/usr/bin/env bash
# Test the TempleOS network code in the TempleDrivers VM. No network card is used.
#   net-test.sh [random packets, default 1000000]
# Runs on the Arch laptop. Copy network/ to ~/network-src and net_vectors.py next to this script first.
#
# After the real code, six copies with a deliberate mistake are tested. Those MUST fail:
# a test that can't notice a mistake proves nothing.
cd ~/Projects/templeos || exit 1
V=TempleDrivers; N=${1:-1000000}; LOG=$PWD/net-test.log
rm -rf netdisc; mkdir netdisc; cp -r ~/network-src netdisc/Net; rm -f netdisc/Net/*.md
python3 net_vectors.py netdisc/Vectors.BIN || exit 1
bad(){ mkdir "netdisc/$1"; cp netdisc/Net/*.HC "netdisc/$1"; sed -i "$3" "netdisc/$1/$2"; cmp -s "netdisc/Net/$2" "netdisc/$1/$2" && { echo "mistake $1 was not planted"; exit 1; }; }
bad Bad1 PktRd.HC  's/ || n>rd->size-rd->pos//'          # the reader never sees the end
bad Bad2 NetPkt.HC 's/total<20 || total>left/total<20/'  # believes the length inside the packet
bad Bad3 NetPkt.HC 's/rd->bad || len!=size/rd->bad/'      # ignores a wrong UDP length
bad Bad4 PktWr.HC  's/ || n>w->max-w->pos//'            # the writer never sees the end
bad Bad5 NetDNS.HC 's/ || to>=limit//'                    # DNS names may jump in circles. Hangs, so it runs last.
bad Bad6 NetDHCP.HC 's/if (!done || /if (/'               # DHCP message without an end
python3 redsea_iso.py build net.iso netdisc >/dev/null || exit 1

systemctl --user stop temple-drivers-gui 2>/dev/null
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
rm -f "$LOG"
VBoxManage modifyvm $V --audio-driver null --uart1 0x3F8 4 --uart-mode1 file "$LOG"
VBoxManage storageattach $V --storagectl IDE --port 1 --device 0 --type dvddrive --medium $PWD/net.iso
VBoxManage startvm $V --type headless | tail -1; sleep 6
VBoxManage controlvm $V keyboardputstring 1; sleep 16; VBoxManage controlvm $V keyboardputstring n; sleep 3
k(){ VBoxManage controlvm $V keyboardputstring "$1"; sleep .6; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep "$2"; }
run(){ # folder, packets
  local before; before=$(grep -c DONE "$LOG" 2>/dev/null)
  k "#include \"T:/$1/MakeNet\"" 2; k "#include \"T:/$1/NetTest\"" 2; k "NetTestAll($2);" 1
  for _ in $(seq ${3:-90}); do [ "$(grep -c DONE "$LOG")" -gt "${before:-0}" ] && return; sleep 1; done; echo "$1: no answer after that long"
}
run Net "$N"; VBoxManage controlvm $V screenshotpng net-test.png; cat "$LOG"
for b in Bad1 Bad2 Bad3 Bad4 Bad6 Bad5; do echo "== $b, must show errors"; s=$(wc -l < "$LOG"); run $b 20000 15; tail -n +$((s + 1)) "$LOG" | grep -E 'VECTORS|BUILD|FUZZ|MESSAGES'; done
VBoxManage controlvm $V screenshotpng net-test-bad.png
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
VBoxManage modifyvm $V --uart1 off

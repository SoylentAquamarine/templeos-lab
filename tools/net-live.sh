#!/usr/bin/env bash
# TempleOS talks to TempleNet, the Linux VM, over the private virtual network. Runs on the Arch laptop.
# Copy network/ to ~/network-src and drivers/ to ~/drivers-src first. Needs net_peer.py (see there).
#
# Linux records all traffic and is the judge: it checks our addresses, lengths and checksums.
cd ~/Projects/templeos || exit 1
V=TempleDrivers; ME=10.77.0.2
peer(){ timeout 60 python3 net_peer.py run "$1"; }
rm -rf livedisc; mkdir livedisc; cp -r ~/drivers-src livedisc/Drivers; cp -r ~/network-src livedisc/Net; rm -f livedisc/*/*.md livedisc/*/*.png
python3 redsea_iso.py build live.iso livedisc >/dev/null || exit 1
python3 net_peer.py start || exit 1
systemctl --user stop temple-drivers-gui 2>/dev/null
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
VBoxManage modifyvm $V --nic1 intnet --intnet1 temple-test --nic-type1 82540EM --cable-connected1 on
VBoxManage storageattach $V --storagectl IDE --port 1 --device 0 --type dvddrive --medium $PWD/live.iso
VBoxManage startvm $V --type headless | tail -1; sleep 6
VBoxManage controlvm $V keyboardputstring 1; sleep 16; VBoxManage controlvm $V keyboardputstring n; sleep 3
k(){ VBoxManage controlvm $V keyboardputstring "$1"; sleep 1; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep "$2"; }
k 'Adam("#include \"T:/Drivers/MakeDrivers\";#include \"T:/Net/MakeNet\";#include \"T:/Net/Net\";");' 9
peer 'killall tcpdump 2>/dev/null; ip neigh flush dev eth0; tcpdump -U -n -i eth0 -w /tmp/t.pcap >/dev/null 2>&1 & sleep 1' >/dev/null
k 'DocClear;NetUp;' 3
k 'NetPing(NetIP(10,77,0,1));' 3
k 'NetPing(NetIP(10,77,0,9),1);' 5     # nobody there
k 'NetPing(NetIP(8,8,8,8));' 1          # outside the fence, must not be sent
k 'NetRep;' 1
VBoxManage controlvm $V screenshotpng net-live.png
echo "== What Linux saw"; peer 'killall tcpdump; sleep 1; tcpdump -vv -e -n -r /tmp/t.pcap 2>/dev/null; echo "bad checksums: $(tcpdump -vv -n -r /tmp/t.pcap 2>/dev/null | grep -ci -E "bad|wrong|incorrect")"; echo "sent outside 10.77.0.x: $(tcpdump -n -r /tmp/t.pcap "ip and not net 10.77.0.0/24" 2>/dev/null | wc -l)"'

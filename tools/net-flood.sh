#!/usr/bin/env bash
# After net-live.sh, with both VMs still running: flood TempleOS from TempleNet, then check that it
# still works, still knows the right card for 10.77.0.1, and really stops at NetDown.
cd ~/Projects/templeos || exit 1
V=TempleDrivers; MAC=08:00:27:e8:25:71
peer(){ timeout 90 python3 net_peer.py run "$1"; }
k(){ VBoxManage controlvm $V keyboardputstring "$1"; sleep 1; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep "$2"; }
peer "cat > /tmp/flood.py <<'EOF'
$(cat net_flood.py)
EOF
wc -c < /tmp/flood.py" >/dev/null
k 'DocClear;NetPing(NetIP(10,77,0,1),1);NetListen(25000);' 0
peer "python3 /tmp/flood.py $MAC ${1:-20000}"; sleep 16
k 'NetPing(NetIP(10,77,0,1));NetRep;' 5
k '"%012X\n",NetARP(NetIP(10,77,0,1));' 2
VBoxManage controlvm $V screenshotpng net-flood.png
echo "TempleNet's real card: $(peer 'cat /sys/class/net/eth0/address')"
k 'NetDown;NetPing(NetIP(10,77,0,1));' 2
echo "After NetDown, asking for TempleOS from Linux (must get nothing):"
peer 'ip neigh flush dev eth0; ping -c2 -W1 10.77.0.2 | tail -2; ip neigh show 10.77.0.2'
VBoxManage controlvm $V screenshotpng net-flood2.png

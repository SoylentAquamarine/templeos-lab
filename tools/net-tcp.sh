#!/usr/bin/env bash
# Test TCP between TempleOS and Linux on the private network. Runs on the Arch laptop.
#   net-tcp.sh boot        start both machines and the Linux side of the tests
#   net-tcp.sh 1           good network, odd situations
#   net-tcp.sh 2 [KB]      lost, repeated, swapped and damaged packets
#   net-tcp.sh 3           while Linux forges resets
#   net-tcp.sh 4 [N]       N short connections, and is memory given back?
# Results come out of TempleOS through its serial port.
cd ~/Projects/templeos || exit 1
V=TempleDrivers; LOG=$PWD/net-tcp.log
peer(){ timeout 100 python3 net_peer.py run "$1"; }
case $1 in
boot)
  sed "s/--uart1 off/--uart1 0x3F8 4 --uart-mode1 file ${LOG//\//\\/}/" net-boot.sh > .net-tcp-boot.sh; rm -f "$LOG"; bash .net-tcp-boot.sh | tail -1; rm .net-tcp-boot.sh
  peer "cat > /tmp/srv.py <<'EOF'
$(cat net_tcp_server.py)
EOF
killall python3 2>/dev/null; sleep .3; nohup python3 /tmp/srv.py >/tmp/srv.log 2>&1 &
sleep 1; netstat -lnt | grep -c ':70\|:8080'"
  ./net-do.sh tcp 'NetUp;@10' '#include "T:/Net/NetTest"@2' '#include "T:/Net/NetTCPTest"@2' ;;
1|2|3|4)
  before=$(wc -l < "$LOG" 2>/dev/null || echo 0)
  [ "$1" = 3 ] && { peer 'python3 /tmp/srv.py rst 25' & sleep 8; }
  ./net-do.sh tcp "DocClear;NetTCPTest$1${2:+($2)};@1"
  for _ in $(seq 110); do tail -n +$((before + 1)) "$LOG" | grep -q DONE && break; sleep 1; done
  wait; tail -n +$((before + 1)) "$LOG"; VBoxManage controlvm $V screenshotpng do-tcp.png ;;
esac

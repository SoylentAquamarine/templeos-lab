#!/usr/bin/env bash
# Start TempleNet and TempleDrivers on the private test network, with drivers and network code loaded.
# Runs on the Arch laptop. Copy network/ to ~/network-src , drivers/ to ~/drivers-src and settings/ to ~/settings-src first.
# After this, net-do.sh types commands.
cd ~/Projects/templeos || exit 1
V=TempleDrivers
rm -rf livedisc; mkdir livedisc; cp -r ~/drivers-src livedisc/Drivers; cp -r ~/network-src livedisc/Net; cp -r ~/settings-src livedisc/Settings; cp -r ~/help-src livedisc/Help; rm -f livedisc/*/*.md livedisc/*/*.png
systemctl --user stop temple-drivers-gui 2>/dev/null
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
python3 redsea_iso.py build live.iso livedisc >/dev/null || exit 1
python3 net_peer.py start || exit 1
VBoxManage modifyvm $V --nic1 intnet --intnet1 temple-test --nic-type1 82540EM --cable-connected1 on --audio-driver pulse --audio-controller ac97 --uart1 off
VBoxManage storageattach $V --storagectl IDE --port 1 --device 0 --type dvddrive --medium $PWD/live.iso
VBoxManage startvm $V --type headless | tail -1; sleep 6
VBoxManage controlvm $V keyboardputstring 1; sleep 16; VBoxManage controlvm $V keyboardputstring n; sleep 3
./net-do.sh boot 'Adam("#include \"T:/Drivers/MakeDrivers\";#include \"T:/Net/MakeNetAll\";");@12'

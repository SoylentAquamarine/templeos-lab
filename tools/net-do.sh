#!/usr/bin/env bash
# Type commands into the TempleDrivers VM and take a picture: net-do.sh PICTURE-NAME 'command@seconds' ...
cd ~/Projects/templeos || exit 1
V=TempleDrivers; name=$1; shift
for c in "$@"; do
  VBoxManage controlvm $V keyboardputstring "${c%@*}"; sleep 1; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep "${c##*@}"
done
VBoxManage controlvm $V screenshotpng "do-$name.png"

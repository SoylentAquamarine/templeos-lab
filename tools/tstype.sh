#!/bin/sh
# TempleStorage only. Type one stdin line, press Enter, wait $1 s, screenshot.
V=${TV:-TempleStorage}
L=$(cat)
VBoxManage controlvm $V keyboardputstring "$L"
sleep 1
VBoxManage controlvm $V keyboardputscancode 1c 9c
sleep "${1:-5}"
VBoxManage controlvm $V screenshotpng /tmp/tsx.png

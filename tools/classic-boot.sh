#!/usr/bin/env bash
# Select C only after a fresh BIOS disk boot and an exact menu image match.
set -eu
cd "$HOME/Projects/templeos"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/menu.png"; rmdir "$tmp"' EXIT
tail -n0 -F --sleep-interval=.3 --max-unchanged-stats=2 vm/TempleClassic/Logs/VBox.log |
while IFS= read -r line; do
  [[ $line == *"BIOS: Booting from Hard Disk"* ]] || continue
  for attempt in {1..6}; do
    sleep .4
    VBoxManage controlvm TempleClassic screenshotpng "$tmp/menu.png" || break
    if cmp -s "$tmp/menu.png" boot-choice.png; then
      VBoxManage controlvm TempleClassic keyboardputscancode 02 82
      break
    fi
  done
done

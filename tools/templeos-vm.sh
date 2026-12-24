#!/usr/bin/env bash
# Manage a TempleOS VirtualBox VM on Linux.
#   create       download and check the ISO, then create the VM
#   start        start it (in a window, or headless if there is no display)
#   stop         power it off
#   eject        remove the install disc
#   shot FILE    save a screenshot
#   status       show whether it is running
# Files go in $TEMPLEOS_DIR (default ~/Projects/templeos).
set -euo pipefail

VM=TempleOS
DIR="${TEMPLEOS_DIR:-$HOME/Projects/templeos}"
ISO="$DIR/TempleOS.ISO"
URL=https://templeos.org/Downloads/TempleOS.ISO
SHA256=5d0fc944e5d89c155c0fc17c148646715bc1db6fa5750c0b913772cfec19ba26

driver() { grep -q '^vboxdrv ' /proc/modules || sudo modprobe vboxdrv; }

case "${1:-}" in
  create)
    driver
    mkdir -p "$DIR"
    [ -f "$ISO" ] || curl -fL -o "$ISO" "$URL"
    echo "$SHA256  $ISO" | sha256sum -c -
    disk="$DIR/vm/$VM/$VM.vdi"
    VBoxManage createvm --name "$VM" --ostype Other_64 --register --basefolder "$DIR/vm"
    VBoxManage modifyvm "$VM" --memory 1024 --cpus 1 --vram 16 --ioapic on \
      --nic1 none --audio-enabled off --boot1 dvd --boot2 disk --boot3 none --rtcuseutc off
    VBoxManage createmedium disk --filename "$disk" --size 2048
    VBoxManage storagectl "$VM" --name IDE --add ide --controller PIIX4
    VBoxManage storageattach "$VM" --storagectl IDE --port 0 --device 0 --type hdd --medium "$disk"
    VBoxManage storageattach "$VM" --storagectl IDE --port 1 --device 0 --type dvddrive --medium "$ISO"
    ;;
  start)
    driver
    if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then type=gui; else type=headless; fi
    VBoxManage startvm "$VM" --type "$type"
    ;;
  stop)   VBoxManage controlvm "$VM" poweroff ;;
  eject)  VBoxManage storageattach "$VM" --storagectl IDE --port 1 --device 0 --type dvddrive --medium emptydrive ;;
  shot)   VBoxManage controlvm "$VM" screenshotpng "${2:?give a file name}" ;;
  status) VBoxManage showvminfo "$VM" --machinereadable | grep '^VMState=' ;;
  *)      sed -n '2,9p' "$0"; exit 2 ;;
esac

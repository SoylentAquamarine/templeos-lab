#!/bin/sh
# Build BOOTX64.EFI (run on linuxbox: needs clang + lld).
set -e
cd "$(dirname "$0")"
clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector -fshort-wchar \
  -mno-red-zone -mno-stack-arg-probe -fno-builtin -O2 -Wall -nostdlib \
  -fuse-ld=lld-link -Wl,-subsystem:efi_application -Wl,-entry:efi_main \
  -o BOOTX64.EFI loader.c tramp.S
ls -l BOOTX64.EFI

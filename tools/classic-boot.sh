#!/usr/bin/env bash
# Select C only when a fresh BIOS menu matches this VM's saved reference image.
set -Eeuo pipefail

PROJECT_ROOT="$HOME/Projects/templeos"
VM_LOG="$PROJECT_ROOT/vm/TempleClassic/Logs/VBox.log"
REFERENCE="$PROJECT_ROOT/boot-choice.png"
TMP_DIR="$(mktemp -d)"
SCREENSHOT="$TMP_DIR/boot-menu.png"
trap 'rm -rf "$TMP_DIR"' EXIT

log() {
  printf '%s classic-boot[%s] %-5s %s\n' "$(date --iso-8601=seconds)" "$$" "$1" "$2"
}

on_error() {
  local rc=$?
  log ERROR "watcher failed at line $1 with exit code $rc"
  exit "$rc"
}
trap 'on_error $LINENO' ERR

cd "$PROJECT_ROOT"
if [[ ! -r "$REFERENCE" ]]; then
  log ERROR "reference image is missing: $REFERENCE"
  exit 2
fi
log INFO "watching VirtualBox log $VM_LOG"
log DEBUG "reference image SHA-256 $(sha256sum "$REFERENCE" | cut -d' ' -f1)"

while IFS= read -r line; do
  [[ "$line" == *"BIOS: Booting from Hard Disk"* ]] || continue
  log INFO "detected BIOS hard-disk boot; checking boot menu"
  matched=false
  for attempt in {1..10}; do
    sleep 0.4
    if ! VBoxManage controlvm TempleClassic screenshotpng "$SCREENSHOT" >/dev/null 2>&1; then
      log DEBUG "attempt $attempt: VM screenshot unavailable yet"
      continue
    fi
    if cmp -s "$SCREENSHOT" "$REFERENCE"; then
      log INFO "boot menu matched reference on attempt $attempt; selecting drive C"
      VBoxManage controlvm TempleClassic keyboardputscancode 02 82
      log INFO "drive C selection sent"
      matched=true
      break
    fi
    log DEBUG "attempt $attempt: menu image differs (actual $(sha256sum "$SCREENSHOT" | cut -d' ' -f1))"
  done
  if [[ "$matched" == false ]]; then
    log WARN "boot menu did not match after 10 attempts; leaving VM untouched"
  fi
done < <(tail -n0 -F --retry --sleep-interval=0.3 --max-unchanged-stats=2 "$VM_LOG")

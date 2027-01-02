#!/bin/sh
# Shows the notes from the planning chat (docs/progress/NOTES.md on GitHub) that are new or changed
# since the last look. Prints nothing when there is nothing new. Doesn't touch the working tree.
#   tools/notes.sh          look once
#   tools/notes.sh --list   the titles of all open notes
#   tools/notes.sh 47       one note, also from NOTES-OLDER.md
#   tools/notes.sh --all    all open notes in full (long)
#   tools/notes.sh --wait   look every 90 seconds, stop at the first news
# At the very first look it shows the titles only, and remembers all of them as seen.
cd "$(dirname "$0")/.." || exit 1
seen="$(git rev-parse --git-common-dir)/calicos-notes-seen2"
dir=docs/progress
open() { git show "origin/main:$dir/NOTES.md" 2>/dev/null | sed -n '/^## Open/,/^## Done/p' | sed '1d;$d'; }
# A note begins with **NUMBER. and ends where the next one begins
titles() { grep -E '^\*\*[0-9]+\.' | sed 's/^\*\*\([^*]*\)\*\*.*/\1/'; }
one() { awk -v n="$1" '/^## /{p=0} /^\*\*[0-9]+\./{p=(index($0,"**" n ".")==1)} p'; }
get() { git fetch -q origin main:refs/remotes/origin/main 2>/dev/null; }
look() {
  get || return 1   # no network: try again later
  new="$(open)"
  [ -n "$new" ] || return 1
  sums="$(printf '%s\n' "$new" | sed -n 's/^\*\*\([0-9][0-9]*\)\..*/\1/p' | while read -r n; do
    echo "$n $(printf '%s\n' "$new" | one "$n" | git hash-object --stdin)"; done)"
  if [ ! -f "$seen" ]; then
    printf '%s\n' "$sums" > "$seen"
    echo "First look. Open notes, one is shown with tools/notes.sh NUMBER:"
    printf '%s\n' "$new" | titles
    return 0
  fi
  news="$(printf '%s\n' "$sums" | grep -vxFf "$seen")"
  printf '%s\n' "$sums" > "$seen"
  [ -n "$news" ] || return 1
  printf '%s\n' "$news" | while read -r n _; do printf '%s\n' "$new" | one "$n"; done
}
case "$1" in
  --wait) until look; do sleep 90; done ;;
  --all) get; open ;;
  --list) get; open | titles ;;
  [0-9]*) get; for f in NOTES.md NOTES-OLDER.md; do git show "origin/main:$dir/$f" 2>/dev/null | one "$1"; done ;;
  *) look || true ;;
esac

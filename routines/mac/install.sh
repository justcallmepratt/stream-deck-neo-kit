#!/bin/bash
# Copies the routines into ~/StreamDeck next to the stream-deck-neo-kit scripts.
# Never overwrites your routines.conf or smart-home/urls.env; asks before
# replacing a routine script that differs. Changes no system settings.
set -u
src="$(cd "$(dirname "$0")" && pwd)"
dest="${1:-$HOME/StreamDeck}"

if [ ! -f "$dest/config.sh" ]; then
  echo "No $dest/config.sh: install stream-deck-neo-kit first (its README, Quick start)."
  exit 1
fi
mkdir -p "$dest/lib" "$dest/smart-home"

copy() { # copy <relative path>
  local rel="$1" answer=""
  if [ -f "$dest/$rel" ] && ! cmp -s "$src/$rel" "$dest/$rel"; then
    read -r -p "Replace $dest/$rel with the new version? [y/N] " answer || answer=""
    case "$answer" in y|Y) ;; *) echo "kept $rel"; return ;; esac
  fi
  cp "$src/$rel" "$dest/$rel" && echo "installed $rel"
}

copy start-coding.command
copy wind-down.command
copy lib/routine-lib.sh
copy smart-home/trigger.sh
copy smart-home/urls.example
copy smart-home/.gitignore
if [ -f "$dest/routines.conf" ]; then
  echo "kept your routines.conf (compare with $src/routines.conf for new settings)"
else
  cp "$src/routines.conf" "$dest/routines.conf" && echo "installed routines.conf"
fi
chmod +x "$dest/start-coding.command" "$dest/wind-down.command" "$dest/smart-home/trigger.sh"
[ -f "$dest/smart-home/urls.env" ] && chmod 600 "$dest/smart-home/urls.env"
xattr -dr com.apple.quarantine "$dest/start-coding.command" "$dest/wind-down.command" \
  "$dest/lib" "$dest/smart-home" 2>/dev/null
echo
echo "Next: edit $dest/routines.conf, make the two Shortcuts, then double-click"
echo "$dest/start-coding.command to try it (README, One-time setup)."

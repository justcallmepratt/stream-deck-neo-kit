#!/bin/bash
# Usage: trigger.sh <scene>
# Fires one Alexa routine through its Voice Monkey trigger URL, read from
# urls.env next to this file. The URL is never printed: it carries your token.
dir="$(cd "$(dirname "$0")" && pwd)"
scene="$1"
env_file="$dir/urls.env"

case "$scene" in
  '') echo "usage: trigger.sh <scene>"; exit 2 ;;
  *[!a-z0-9_]*) echo "scene names use a-z, 0-9 and _ only"; exit 2 ;;
esac
if [ ! -f "$env_file" ]; then
  echo "no urls.env yet: copy urls.example to urls.env and paste your Voice Monkey URLs"
  exit 3
fi

url="$(grep -E "^${scene}=" "$env_file" | tail -n 1 | cut -d= -f2- | tr -d '"'"'"' \r')"
case "$url" in
  '') echo "no URL for \"$scene\" in urls.env"; exit 3 ;;
  https://*) ;;
  *) echo "the URL for \"$scene\" must start with https://"; exit 3 ;;
esac

# The URL goes to curl on stdin, not as an argument, so it never shows in ps.
if printf 'url = "%s"\n' "$url" | curl -fsS --max-time 10 -o /dev/null -K - 2>/dev/null; then
  exit 0
fi
echo "Voice Monkey didn't accept the \"$scene\" trigger (check the URL in urls.env)"
exit 1

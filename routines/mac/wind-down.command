#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Wind down: one key closes the coding day on the Mac.
# Checks every repo for unsaved or unpushed work first, and only stashes when
# you say so. Never pushes, commits, deletes branches or removes Docker data.

ROUTINE_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$ROUTINE_DIR/config.sh"
# shellcheck source=routines.conf
source "$ROUTINE_DIR/routines.conf"
# shellcheck source=lib/routine-lib.sh
source "$ROUTINE_DIR/lib/routine-lib.sh"
require_config

echo "Wind down: $(date '+%a %b %d, %H:%M')"

# Reports one repo's state and offers to stash uncommitted changes.
check_repo() {
  local repo="$1" name branch status dirty ahead stashes upstream
  name="$(basename "$repo")"
  # git -C "" means the current folder, so an empty entry must never reach git.
  if [ -z "$repo" ] || [ ! -d "$repo" ]; then
    skip "${name:-empty entry}: not found ($repo)"
    return 0
  fi
  if ! git -C "$repo" rev-parse --git-dir >/dev/null 2>&1; then
    skip "$name: not found or not a git repo ($repo)"
    return 0
  fi
  branch="$(git -C "$repo" rev-parse --abbrev-ref HEAD 2>/dev/null)"
  if ! status="$(git -C "$repo" status --porcelain 2>&1)"; then
    warn "$name: git status failed, so it can't be checked ($status)"
    return 0
  fi
  if [ -z "$status" ]; then dirty=0; else dirty="$(printf '%s\n' "$status" | wc -l | tr -d ' ')"; fi
  stashes="$(git -C "$repo" stash list 2>/dev/null | wc -l | tr -d ' ')"
  if upstream="$(git -C "$repo" rev-parse --abbrev-ref '@{u}' 2>/dev/null)"; then
    ahead="$(git -C "$repo" rev-list --count '@{u}..HEAD' 2>/dev/null)"
  else
    upstream=""
    ahead="$(git -C "$repo" rev-list --count HEAD 2>/dev/null)"
  fi
  if [ -z "$ahead" ]; then
    warn "$name: couldn't count unpushed commits"
    ahead="?"
  fi

  if [ "$dirty" = "0" ] && [ "$ahead" = "0" ]; then
    ok "$name ($branch): clean and pushed"
  else
    echo "  $name ($branch):"
    [ "$dirty" != "0" ] && echo "    $dirty uncommitted file(s)"
    if [ -n "$upstream" ] && [ "$ahead" != "0" ]; then
      echo "    $ahead commit(s) not pushed to $upstream (press Git push when ready)"
    elif [ -z "$upstream" ]; then
      echo "    no upstream branch set, so git can't tell what's pushed"
    fi
    WARNINGS=$((WARNINGS + 1))
  fi
  [ "$stashes" != "0" ] && echo "    $stashes older stash(es) waiting (git stash list)"

  if [ "$dirty" != "0" ]; then
    if ask "Stash $name's changes for tomorrow?" n; then
      if git -C "$repo" stash push --include-untracked \
        -m "wind-down $(date '+%Y-%m-%d %H:%M')" >/dev/null 2>&1; then
        ok "stashed; bring it back with: git -C \"$repo\" stash pop"
      else
        warn "stash failed in $name; your changes are untouched"
      fi
    else
      echo "    left as is"
    fi
  fi
}

# Offers to stop whatever is listening on a dev port. Skips Docker's own
# port forwarders: containers are stopped with Compose below.
stop_port() {
  local port="$1" pid comm found=0
  for pid in $(lsof -nP -t -iTCP:"$port" -sTCP:LISTEN 2>/dev/null); do
    found=1
    comm="$(ps -p "$pid" -o comm= 2>/dev/null | sed 's|.*/||')"
    case "$comm" in
      com.docker*|vpnkit*|Docker*|docker*)
        skip "port $port belongs to Docker ($comm)"
        continue ;;
    esac
    if ask "Stop $comm (pid $pid) on port $port?" n; then
      if kill -TERM "$pid"; then
        ok "asked $comm on port $port to stop"
      else
        warn "couldn't stop pid $pid"
      fi
    else
      echo "  left $comm running on port $port"
    fi
  done
  [ "$found" = "0" ] && skip "nothing listening on port $port"
  return 0
}

step "Unsaved work"
for repo in "${REPOS[@]}"; do check_repo "$repo"; done

step "Dev servers"
if have lsof; then
  for port in $DEV_PORTS; do stop_port "$port"; done
else
  skip "lsof isn't available"
fi

step "Local services"
if [ -n "$COMPOSE_SERVICES" ] && docker_up && file="$(compose_file)"; then
  if (cd "$PROJECT_DIR" && docker compose -f "$file" stop >/dev/null 2>&1); then
    ok "stopped the project's containers (data kept)"
  else
    warn "docker compose stop failed"
  fi
else
  skip "Docker isn't running or there is nothing to stop"
fi
if [ "$QUIT_DOCKER_AT_WIND_DOWN" = "1" ]; then
  quit_app "Docker"
fi

step "Keep awake"
keep_awake_stop

step "Apps"
if [ "${#QUIT_AT_WIND_DOWN[@]}" -gt 0 ]; then
  for app in "${QUIT_AT_WIND_DOWN[@]}"; do quit_app "$app"; done
else
  skip "no apps listed"
fi

step "Focus"
run_shortcut "$FOCUS_OFF_SHORTCUT"

step "Lights"
lights "$LIGHTS_WIND_DOWN_SCENE"

if [ "$OFFER_DISPLAY_SLEEP" = "1" ] && interactive; then
  step "Display"
  if ask "Sleep the display now?" n; then
    finish "Wind down" nopause
    pmset displaysleepnow || echo "pmset couldn't sleep the display"
    exit 0
  fi
fi

finish "Wind down"

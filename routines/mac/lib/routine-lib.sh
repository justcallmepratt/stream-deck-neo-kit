# shellcheck shell=bash
# Shared helpers for start-coding.command and wind-down.command.
# Sourced, not run. Written for /bin/bash 3.2 (the version macOS ships):
# no associative arrays, no mapfile, no ${var,,}.

ROUTINE_STATE_DIR="${ROUTINE_STATE_DIR:-$HOME/.stream-deck-routines}"
KEEP_AWAKE_PID_FILE="$ROUTINE_STATE_DIR/keep-awake.pid"
if [ "${#APP_DIRS[@]}" -eq 0 ]; then
  APP_DIRS=("/Applications" "$HOME/Applications" "/System/Applications")
fi
WARNINGS=0

step() { printf '\n== %s ==\n' "$1"; }
ok()   { printf '  ok: %s\n' "$1"; }
skip() { printf '  skipped: %s\n' "$1"; }
warn() { printf '  ! %s\n' "$1"; WARNINGS=$((WARNINGS + 1)); }

have() { command -v "$1" >/dev/null 2>&1; }

# True when the routine can ask questions. ROUTINE_INTERACTIVE=1/0 overrides
# the check (used by the tests); otherwise it asks only in a real terminal.
interactive() {
  case "${ROUTINE_INTERACTIVE:-}" in
    1) return 0 ;;
    0) return 1 ;;
  esac
  [ -t 0 ]
}

# ask "Question" default(y|n) -> returns 0 for yes. Times out to the default.
ask() {
  local prompt="$1" default="$2" answer hint="[y/N]"
  [ "$default" = "y" ] && hint="[Y/n]"
  if ! interactive; then
    [ "$default" = "y" ]
    return
  fi
  read -r -t 60 -p "  $prompt $hint " answer || answer=""
  [ -z "$answer" ] && answer="$default"
  case "$answer" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

app_installed() {
  local d
  for d in "${APP_DIRS[@]}"; do
    [ -d "$d/$1.app" ] && return 0
  done
  return 1
}

# "is running" launches nothing and needs no Automation permission.
app_running() {
  [ "$(osascript -e "application \"$1\" is running" 2>/dev/null)" = "true" ]
}

# Runs a command and turns a failure into a visible warning.
# Usage: try "what it does" command args...
try() {
  local what="$1"; shift
  if "$@"; then ok "$what"; else warn "couldn't: $what"; fi
}

# Stops with a readable message when config.sh or routines.conf is missing or
# PROJECT_DIR is empty, instead of running against the wrong folder.
require_config() {
  if [ -z "${PROJECT_DIR:-}" ]; then
    echo "PROJECT_DIR isn't set: check config.sh and routines.conf in $ROUTINE_DIR."
    [ -t 0 ] && read -r -p "Press Return to close. " _
    exit 1
  fi
}

# git that never stops to ask for a password or passphrase.
git_quiet() {
  GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=5" git "$@"
}

# Quits an app the polite way, so it can ask to save. The first time, macOS asks
# whether Terminal may control that app (Automation permission).
quit_app() {
  if ! app_running "$1"; then
    if app_installed "$1"; then skip "$1 isn't open"
    else skip "no app named \"$1\" in Applications (check the name in routines.conf)"; fi
    return 0
  fi
  # The timeout stops a save or confirm-exit dialog from holding the routine for minutes.
  if osascript -e "with timeout of 15 seconds" -e "tell application \"$1\" to quit" \
    -e "end timeout" >/dev/null 2>&1; then
    ok "asked $1 to quit"
  else
    warn "$1 didn't quit yet (it may be asking you something, or Terminal lacks Automation permission)"
  fi
}

run_shortcut() {
  local name="$1"
  if [ -z "$name" ]; then
    skip "no Shortcut set"
    return 0
  fi
  if ! have shortcuts; then
    warn "the shortcuts command isn't available (needs macOS 12 or later)"
    return 0
  fi
  if ! shortcuts list 2>/dev/null | grep -Fxq "$name"; then
    warn "no Shortcut named \"$name\" yet; make it in the Shortcuts app (README, One-time setup)"
    return 0
  fi
  if shortcuts run "$name" >/dev/null 2>&1; then
    ok "ran Shortcut \"$name\""
  else
    warn "Shortcut \"$name\" failed"
  fi
}

lights() {
  local scene="$1" helper="$ROUTINE_DIR/smart-home/trigger.sh" out
  if [ -z "$scene" ]; then
    skip "no light scene set"
    return 0
  fi
  if [ ! -x "$helper" ]; then
    skip "smart-home/trigger.sh isn't installed"
    return 0
  fi
  if out="$("$helper" "$scene" 2>&1)"; then
    ok "lights: $scene"
  else
    warn "lights: $out"
  fi
}

docker_up() { have docker && docker info >/dev/null 2>&1; }

# Starts Docker Desktop if needed and waits for the engine. Returns 1 if it isn't ready.
start_docker() {
  local waited=0
  if docker_up; then
    ok "Docker is running"
    return 0
  fi
  if ! app_installed "Docker"; then
    warn "Docker Desktop isn't installed"
    return 1
  fi
  if ! open -a Docker; then
    warn "couldn't open Docker Desktop"
    return 1
  fi
  printf '  starting Docker Desktop'
  while [ "$waited" -lt "${DOCKER_WAIT_SECONDS:-120}" ]; do
    if docker_up; then
      printf '\n'
      ok "Docker is running"
      return 0
    fi
    sleep 3
    waited=$((waited + 3))
    printf '.'
  done
  printf '\n'
  warn "Docker didn't start within ${DOCKER_WAIT_SECONDS:-120} s"
  return 1
}

compose_file() {
  local f
  for f in compose.yaml compose.yml docker-compose.yaml docker-compose.yml; do
    if [ -f "$PROJECT_DIR/$f" ]; then
      echo "$PROJECT_DIR/$f"
      return 0
    fi
  done
  return 1
}

# Starts a background caffeinate for N hours, unless one from an earlier press is still running.
keep_awake_start() {
  local hours="$1" pid
  case "$hours" in
    ''|0) skip "KEEP_AWAKE_HOURS is 0"; return 0 ;;
    *[!0-9]*) warn "KEEP_AWAKE_HOURS must be whole hours (it is \"$hours\")"; return 0 ;;
  esac
  if keep_awake_pid >/dev/null; then
    ok "already keeping the Mac awake"
    return 0
  fi
  mkdir -p "$ROUTINE_STATE_DIR"
  # Detached into its own session, so closing the Terminal window neither
  # stops it nor asks whether to terminate it.
  perl -MPOSIX -e 'setsid(); exec @ARGV or die' caffeinate -dims -t $((hours * 3600)) \
    </dev/null >/dev/null 2>&1 &
  pid=$!
  echo "$pid" >"$KEEP_AWAKE_PID_FILE"
  ok "keeping the Mac awake for $hours h"
}

# Prints the saved caffeinate pid if that process is still caffeinate.
keep_awake_pid() {
  local pid
  [ -f "$KEEP_AWAKE_PID_FILE" ] || return 1
  pid="$(cat "$KEEP_AWAKE_PID_FILE")"
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  if [ "$(ps -p "$pid" -o comm= 2>/dev/null | sed 's|.*/||')" = "caffeinate" ]; then
    echo "$pid"
    return 0
  fi
  return 1
}

keep_awake_stop() {
  local pid
  if pid="$(keep_awake_pid)"; then
    try "stopped keeping the Mac awake" kill "$pid"
  else
    skip "nothing was keeping the Mac awake"
  fi
  rm -f "$KEEP_AWAKE_PID_FILE"
}

# Closes the window by itself when nothing went wrong; waits for Return otherwise.
# finish "Name" [nopause]
finish() {
  local name="$1"
  printf '\n'
  if [ "${2:-}" = "nopause" ]; then
    echo "$name done ($WARNINGS warning(s))."
  elif [ "$WARNINGS" -eq 0 ]; then
    echo "$name done."
    interactive && read -r -t 8 -p "Closing in 8 s (Return closes now). " _
  else
    echo "$name done with $WARNINGS warning(s); see the ! lines above."
    interactive && read -r -p "Press Return to close. " _
  fi
  return 0
}

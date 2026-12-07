#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Start coding: one key gets the Mac ready for a session.
# Safe to press twice: each step checks first and skips what is already done.
# Never pulls, pushes, commits or deletes anything.

ROUTINE_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$ROUTINE_DIR/config.sh"
# shellcheck source=routines.conf
source "$ROUTINE_DIR/routines.conf"
# shellcheck source=lib/routine-lib.sh
source "$ROUTINE_DIR/lib/routine-lib.sh"
require_config

echo "Start coding: $(date '+%a %b %d, %H:%M')"

step "Focus"
run_shortcut "$FOCUS_ON_SHORTCUT"

step "Lights"
lights "$LIGHTS_START_SCENE"

step "Keep awake"
keep_awake_start "$KEEP_AWAKE_HOURS"

if [ "${#QUIT_AT_START[@]}" -gt 0 ]; then
  step "Close distractions"
  for app in "${QUIT_AT_START[@]}"; do quit_app "$app"; done
fi

step "Project"
if [ ! -d "$PROJECT_DIR" ]; then
  warn "PROJECT_DIR not found: $PROJECT_DIR (edit config.sh)"
elif git -C "$PROJECT_DIR" rev-parse --git-dir >/dev/null 2>&1; then
  branch="$(git -C "$PROJECT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null)"
  if git_quiet -C "$PROJECT_DIR" fetch --quiet 2>/dev/null; then
    counts="$(git -C "$PROJECT_DIR" rev-list --left-right --count 'HEAD...@{u}' 2>/dev/null)"
    if [ -n "$counts" ]; then
      ahead="${counts%%[[:space:]]*}"
      behind="${counts##*[[:space:]]}"
      ok "on $branch: $behind behind, $ahead ahead of its remote"
      [ "$behind" != "0" ] && echo "  -> press Git pull to catch up"
    else
      ok "on $branch (no remote branch to compare with)"
    fi
  else
    warn "couldn't reach the remote; showing local state only (on $branch)"
  fi
  dirty="$(git -C "$PROJECT_DIR" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
  [ "$dirty" != "0" ] && echo "  $dirty file(s) changed since the last commit"
else
  ok "$PROJECT_DIR (not a git repo)"
fi

step "Docker and local services"
if [ -z "$COMPOSE_SERVICES" ]; then
  skip "COMPOSE_SERVICES is empty"
elif start_docker; then
  if ! file="$(compose_file)"; then
    skip "no compose file in $PROJECT_DIR"
  elif [ ! -f "$PROJECT_DIR/.env" ]; then
    warn "no .env in $PROJECT_DIR; copy .env.example to .env and fill it in first"
  else
    # Word splitting is wanted: COMPOSE_SERVICES is a space-separated list.
    # shellcheck disable=SC2086
    if (cd "$PROJECT_DIR" && docker compose -f "$file" up -d $COMPOSE_SERVICES); then
      ok "started: $COMPOSE_SERVICES"
    else
      warn "docker compose couldn't start $COMPOSE_SERVICES"
    fi
  fi
fi

step "IDE"
if app_installed "$IDE_APP"; then
  if [ -d "$PROJECT_DIR" ]; then
    try "opened $PROJECT_DIR in $IDE_APP" open -a "$IDE_APP" "$PROJECT_DIR"
  else
    try "opened $IDE_APP" open -a "$IDE_APP"
  fi
else
  warn "$IDE_APP isn't installed (brew install --cask intellij-idea), or change IDE_APP in config.sh"
fi

step "Terminals"
if [ "$OPEN_TERMINAL" = "1" ] && [ -d "$PROJECT_DIR" ]; then
  try "Terminal in $PROJECT_DIR" open -a Terminal "$PROJECT_DIR"
else
  skip "OPEN_TERMINAL is off"
fi
if [ "$START_SERVERS" = "1" ]; then
  for key in run-backend run-frontend; do
    if [ -f "$ROUTINE_DIR/$key.command" ]; then
      try "started $key in its own window" open "$ROUTINE_DIR/$key.command"
    else
      warn "$key.command not found next to this script"
    fi
  done
else
  skip "START_SERVERS is off (use the Run backend / Run frontend keys)"
fi

step "Pages"
if [ -n "$START_URLS" ]; then
  for url in $START_URLS; do
    try "$url" open "$url"
  done
else
  skip "no START_URLS"
fi

finish "Start coding"

#!/bin/bash
# Runs the Mac routines on any Unix box with the macOS commands stubbed out,
# and checks what they would have done. Usage: bash tests/run-mac-tests.sh
# Single quotes are on purpose: the bash -c snippets expand their own $1.
# shellcheck disable=SC2016
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
check() { # check "label" condition...
  local label="$1"; shift
  if "$@"; then pass=$((pass + 1)); echo "  pass: $label"
  else fail=$((fail + 1)); echo "  FAIL: $label"; fi
}
logged() { grep -Fq -- "$1" "$CALLS"; }
not_logged() { ! grep -Fq -- "$1" "$CALLS"; }

setup() {
  T="$(mktemp -d)"
  export HOME="$T/home" CALLS="$T/calls.log" ROUTINE_STATE_DIR="$T/state"
  mkdir -p "$HOME/Applications/IntelliJ IDEA.app" "$HOME/Applications/Docker.app" "$T/bin" "$T/deck/lib" "$T/deck/smart-home"
  : >"$CALLS"
  cp "$here/mac/"*.command "$here/mac/routines.conf" "$T/deck/"
  cp "$here/mac/lib/routine-lib.sh" "$T/deck/lib/"
  cp "$here/mac/smart-home/trigger.sh" "$T/deck/smart-home/"
  printf 'work=https://example.invalid/work?token=SECRET\nbedtime=https://example.invalid/bed?token=SECRET\n' >"$T/deck/smart-home/urls.env"
  # Project repo with a remote, as config.sh would point at.
  git init -q --bare "$T/remote.git"
  git init -q "$HOME/code/personal-web-app"
  (cd "$HOME/code/personal-web-app" && git config user.email t@t && git config user.name t \
    && echo a >a && git add a && git commit -qm init && git branch -M main \
    && git remote add origin "$T/remote.git" && git push -q -u origin main \
    && echo 'services: {}' >docker-compose.yml && echo '.env' >.gitignore && git add -A && git commit -qm compose \
    && git push -q && echo 'X=1' >.env)
  cat >"$T/deck/config.sh" <<CFG
PROJECT_DIR="\$HOME/code/personal-web-app"
BACKEND_DIR="\$PROJECT_DIR/backend"
FRONTEND_DIR="\$PROJECT_DIR/frontend"
FRONTEND_SCRIPT="dev"
IDE_APP="IntelliJ IDEA"
CFG
  # Stubs for macOS-only commands: each logs its arguments.
  for cmd in open pmset; do
    printf '#!/bin/bash\necho "%s $*" >>"$CALLS"\n' "$cmd" >"$T/bin/$cmd"
  done
  # caffeinate must stay alive like the real one so the pid check works.
  printf '#!/bin/bash\necho "caffeinate $*" >>"$CALLS"\nsleep 30\n' >"$T/bin/caffeinate"
  # curl gets the URL on stdin (-K -), so log that too.
  printf '#!/bin/bash\necho "curl $* $(cat)" >>"$CALLS"\n' >"$T/bin/curl"
  cat >"$T/bin/osascript" <<'STUB'
#!/bin/bash
echo "osascript $*" >>"$CALLS"
case "$2" in
  *"is running"*) for a in ${RUNNING_APPS:-}; do case "$2" in *"\"$a\""*) echo true; exit 0;; esac; done; echo false ;;
esac
STUB
  cat >"$T/bin/shortcuts" <<'STUB'
#!/bin/bash
echo "shortcuts $*" >>"$CALLS"
[ "$1" = list ] && printf 'Coding Focus On\nCoding Focus Off\n'
exit 0
STUB
  cat >"$T/bin/docker" <<'STUB'
#!/bin/bash
echo "docker $*" >>"$CALLS"
exit 0
STUB
  cat >"$T/bin/lsof" <<'STUB'
#!/bin/bash
echo "lsof $*" >>"$CALLS"
STUB
  chmod +x "$T/bin/"* "$T/deck/"*.command "$T/deck/smart-home/trigger.sh"
  export PATH="$T/bin:$PATH" RUNNING_APPS=""
}
teardown() { pkill -f "$T" 2>/dev/null; rm -rf "$T"; }

echo "start-coding, non-interactive"
setup
out="$(ROUTINE_INTERACTIVE=0 bash "$T/deck/start-coding.command" 2>&1)"
check "focus shortcut runs" logged "shortcuts run Coding Focus On"
check "work lights fire, URL via stdin" logged 'curl -fsS --max-time 10 -o /dev/null -K - url = "https://example.invalid/work'
check "token never printed" bash -c '! grep -q SECRET <<<"$1"' _ "$out"
check "caffeinate for 3 h" logged "caffeinate -dims -t 10800"
check "compose starts supabase-db" logged "up -d supabase-db"
check "IntelliJ opens the project" logged "open -a IntelliJ IDEA $HOME/code/personal-web-app"
check "terminal opens in the project" logged "open -a Terminal $HOME/code/personal-web-app"
check "servers not started by default" not_logged "run-backend.command"
check "github page opens" logged "open https://github.com/justcallmepratt/personal-web-app"
check "reports branch state" grep -q "on main: 0 behind, 0 ahead" <<<"$out"
check "no warnings" grep -q "Start coding done." <<<"$out"
: >"$CALLS"
ROUTINE_INTERACTIVE=0 bash "$T/deck/start-coding.command" >/dev/null 2>&1
check "second press keeps one caffeinate" not_logged "caffeinate -dims"
teardown

echo "start-coding, missing pieces"
setup
rm -rf "$HOME/Applications/IntelliJ IDEA.app" "$HOME/code/personal-web-app/.env" "$T/deck/smart-home/urls.env"
out="$(ROUTINE_INTERACTIVE=0 bash "$T/deck/start-coding.command" 2>&1)"
check "warns IntelliJ missing" grep -q "isn't installed (brew install --cask intellij-idea)" <<<"$out"
check "warns .env missing, no compose up" bash -c 'grep -q "no .env" <<<"$1" && ! grep -q "up -d" "$2"' _ "$out" "$CALLS"
check "lights problem is a warning, not a crash" grep -q "no urls.env yet" <<<"$out"
check "summary counts warnings" grep -q "done with 3 warning" <<<"$out"
teardown

echo "start-coding, bad settings"
setup
sed -i 's/^KEEP_AWAKE_HOURS=.*/KEEP_AWAKE_HOURS=1.5/' "$T/deck/routines.conf"
out="$(ROUTINE_INTERACTIVE=0 bash "$T/deck/start-coding.command" 2>&1)"
check "fractional hours warn, routine carries on" bash -c 'grep -q "must be whole hours" <<<"$1" && grep -q "== Pages ==" <<<"$1"' _ "$out"
printf '# empty\n' >"$T/deck/config.sh"
out="$(ROUTINE_INTERACTIVE=0 bash "$T/deck/wind-down.command" 2>&1)"
check "empty PROJECT_DIR stops before touching git" bash -c 'grep -q "PROJECT_DIR isn.t set" <<<"$1" && ! grep -q "Unsaved work" <<<"$1"' _ "$out"
teardown

echo "wind-down, non-interactive keeps everything"
setup
(cd "$HOME/code/personal-web-app" && echo change >>a && echo new >b && git commit -qam "local only" && echo more >>a)
ROUTINE_INTERACTIVE=0 bash "$T/deck/start-coding.command" >/dev/null 2>&1
out="$(RUNNING_APPS="Docker IntelliJ IDEA" ROUTINE_INTERACTIVE=0 bash "$T/deck/wind-down.command" 2>&1)"
check "reports uncommitted files" grep -q "2 uncommitted file" <<<"$out"
check "reports unpushed commit" grep -q "1 commit(s) not pushed to origin/main" <<<"$out"
check "missing repos skipped" grep -q "ledger-demo: not found" <<<"$out"
check "nothing stashed by default" bash -c '[ -z "$(git -C "$1" stash list)" ]' _ "$HOME/code/personal-web-app"
check "never pushes" not_logged "push"
check "compose stop, no down" bash -c 'grep -q "compose .* stop" "$1" && ! grep -q " down" "$1"' _ "$CALLS"
check "quits Docker and IntelliJ" bash -c 'grep -q "quit app \"Docker\"\|to quit" "$1"' _ "$CALLS"
check "keep-awake stopped" bash -c '[ ! -f "$1/keep-awake.pid" ]' _ "$ROUTINE_STATE_DIR"
check "focus off shortcut" logged "shortcuts run Coding Focus Off"
check "bedtime lights" logged "https://example.invalid/bed"
check "no display sleep without asking" not_logged "pmset"
teardown

echo "wind-down, answering yes to stash"
setup
(cd "$HOME/code/personal-web-app" && echo change >>a)
out="$(printf 'y\ny\n' | ROUTINE_INTERACTIVE=1 OFFER_DISPLAY_SLEEP=0 bash "$T/deck/wind-down.command" 2>&1)"
check "stash created" bash -c 'git -C "$1" stash list | grep -q "wind-down"' _ "$HOME/code/personal-web-app"
check "working tree clean after stash" bash -c '[ -z "$(git -C "$1" status --porcelain)" ]' _ "$HOME/code/personal-web-app"
check "tells how to get it back" grep -q "stash pop" <<<"$out"
teardown

echo "trigger.sh input checks"
setup
check "rejects odd scene names" bash -c '! "$1" "../x" >/dev/null' _ "$T/deck/smart-home/trigger.sh"
printf 'work=http://plain.invalid\n' >"$T/deck/smart-home/urls.env"
check "rejects non-https URLs" bash -c '"$1" work | grep -q "must start with https"' _ "$T/deck/smart-home/trigger.sh"
teardown

echo "install.sh"
setup
mkdir -p "$T/inst" && cp "$T/deck/config.sh" "$T/inst/" && echo 'KEEP=me' >"$T/inst/routines.conf"
echo 'work=https://mine.invalid' >"$T/inst/urls.env.keep"
out="$(bash "$here/mac/install.sh" "$T/inst" </dev/null 2>&1)"
check "installs both routines" bash -c '[ -x "$1/start-coding.command" ] && [ -x "$1/wind-down.command" ]' _ "$T/inst"
check "keeps an existing routines.conf" grep -q "KEEP=me" "$T/inst/routines.conf"
check "refuses without the kit's config.sh" bash -c '! bash "$1" "$2" >/dev/null 2>&1' _ "$here/mac/install.sh" "$T/empty"
teardown

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]

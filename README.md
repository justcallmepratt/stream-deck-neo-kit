# Stream Deck Neo Kit

Layout and Bash key scripts that turn an Elgato Stream Deck Neo into a coding macro pad on a Mac.

[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

No CI badge: the repository has no CI workflow yet. There is no
screenshot either, because the layout has not been built on the device yet; the key grids below are
the design.

## Contents

- [Safety notice](#safety-notice)
- [What and why](#what-and-why)
- [Quick start](#quick-start)
- [Architecture](#architecture)
- [Key decisions](#key-decisions)
- [Tech stack](#tech-stack)
- [Install and run locally](#install-and-run-locally)
- [Testing and quality](#testing-and-quality)
- [Services and terms](#services-and-terms)
- [Where to look](#where-to-look)
- [Limitations, what I learned, what's next](#limitations-what-i-learned-whats-next)
- [Licence](#licence)

## Safety notice

Read this before installing. Every key runs a plain Bash script in a Terminal window, as your user.

| Script | Commands it runs | What it can change or reach |
|---|---|---|
| `open-project.command` | `open -a "$IDE_APP" "$PROJECT_DIR"`, then `open -a Docker` | Launches your IDE and Docker Desktop. |
| `run-backend.command` | `./mvnw spring-boot:run` (or `mvn` if there is no wrapper) in `BACKEND_DIR` | Starts a local server; Maven may download dependencies and writes build output (`target/`). |
| `run-frontend.command` | `npm run "$FRONTEND_SCRIPT"` in `FRONTEND_DIR` | Starts a local dev server; whatever that npm script does, it does. |
| `run-tests.command` | `./mvnw test` (or `mvn test`) in `BACKEND_DIR` | Runs the backend tests; Maven may download dependencies. |
| `git-pull.command` | `git pull --ff-only` in `PROJECT_DIR` | Fetches from your Git remote and fast-forwards the current branch. |
| `git-push.command` | `git status --short --branch`, then `git push` | **Pushes the current branch to your remote.** |
| `open-pr.command` | `gh pr view --web`, or `gh pr create --web` | Talks to GitHub through the GitHub CLI and opens the pull request page in your browser. |
| `health-check.command` | `java -version`, `mvn -v`, `node -v`, `ng version`, `docker info` | Read-only: prints versions and whether Docker is running. |

- **Files:** installing copies `scripts/` to `~/StreamDeck/` and you edit `~/StreamDeck/config.sh`.
  The scripts themselves write nothing outside your project; Git, Maven and npm write what they
  normally write.
- **Quarantine flag:** the setup step `xattr -dr com.apple.quarantine ~/StreamDeck` removes the
  macOS download flag from those files, so Gatekeeper no longer checks them. Read the scripts first.
- **Permissions:** the scripts use no AppleScript or simulated keystrokes, so they need no
  Accessibility or Automation permission of their own.
- **Network:** nothing is sent anywhere by the kit itself. Network traffic comes only from the tools
  it calls: `git pull`/`git push` to your remote, `gh` to GitHub, and Maven or npm fetching
  dependencies.
- **Claude Code:** the optional setup prompt ([`PROMPT.md`](PROMPT.md)) tells Claude to ask before
  overwriting files, and not to push, open pull requests or start servers unless you ask.

## What and why

The Neo has eight keys and two Touch Points, so each key has to earn its place: one press should
replace a chain of clicks done every day. The kit is a three-page layout (every day, coding, plans)
plus eight small scripts behind the coding page. Every script reads one `config.sh`, so pointing the
kit at another project is a five-line edit.

**Status:** designed and written, not yet set up on the device. The scripts were installed to
`~/StreamDeck` on a Mac and the safe keys were run from Terminal (see [Testing and
quality](#testing-and-quality)), but no key has been pressed on a Stream Deck yet. Treat it as a
first version to try and adjust.

**Page 1: every day** (built in the Stream Deck app, no scripts)

| | | | |
|---|---|---|---|
| Start my day | Capture idea | Action mail | Claude |
| Mute mic | Play / pause | Focus | End my day |

**Page 2: coding** (its own profile, meant to switch in when IntelliJ is in front)

| | | | |
|---|---|---|---|
| Open project | Run backend | Run frontend | Run tests |
| Git pull | Git push | Open pull request | Dashboards |

**Page 3: plans:** eight Website keys for the trackers and wiki pages opened every week.

How each kind of key is built:

- **Single links:** the Website action with the page's address.
- **Start my day / End my day:** a Multi Action that opens or closes several things in order.
- **Play / pause, Mute:** system media and hotkey actions, so they work with any player.
- **Focus:** an Apple Shortcut that turns on Do Not Disturb and starts a timer.
- **Coding keys:** the scripts in `scripts/`.

## Quick start

1. `git clone https://github.com/justcallmepratt/stream-deck-neo-kit.git && mkdir -p ~/StreamDeck && cp stream-deck-neo-kit/scripts/* ~/StreamDeck/`
2. `xattr -dr com.apple.quarantine ~/StreamDeck`
3. In the Stream Deck app, drag **System > Open** onto a key and point it at
   `~/StreamDeck/health-check.command`.
4. Press the key. **Check:** a Terminal window lists `== Java ==`, `== Maven ==`, `== Node ==`,
   `== Angular ==` and `== Docker ==` with a version or "not found" under each, then waits for
   Return.

The health check needs no settings. For the other keys, edit `~/StreamDeck/config.sh` first.

## Architecture

```mermaid
flowchart LR
  K[Key press on the Neo] --> A[Stream Deck app: System > Open]
  A --> S["~/StreamDeck/*.command"]
  S --> C[config.sh]
  S --> T[Terminal window]
  T --> X[git / gh / Maven / npm / open -a]
  P[Claude Code + PROMPT.md] -. one-time setup .-> S
```

Claude Code is only in the setup path: it fills in `config.sh`, copies the scripts and runs the
safe ones. A key press goes straight from the Stream Deck app to a script in Terminal.

## Key decisions

- **Plain `.command` files, not a plugin:** macOS opens them in Terminal, so output and errors stay visible with no build step.
- **One `config.sh` for every script:** switching projects is a five-line edit instead of editing eight files.
- **Pages by context, with the coding page as its own profile tied to the IDE:** eight keys go further when the page changes with the task.

## Tech stack

| Part | Version | Why |
|---|---|---|
| Elgato Stream Deck Neo | 8 keys, 2 Touch Points, Infobar | The device the layout is designed for. |
| Stream Deck app (macOS) | 7.0 or later for Key Logic; earlier versions work without it | System > Open, Website, Multi Action and profile switching. |
| Bash | `/bin/bash` as shipped with macOS (3.2) | Every Mac has it; the scripts use nothing newer. |
| macOS | Tested on macOS 27, Apple silicon | `.command` files, `open -a` and `xattr` are macOS-only. |
| GitHub CLI (`gh`) | Any version with `pr view --web` and `pr create --web` | Only for the Open pull request key. |
| Claude Code | Optional | Runs [`PROMPT.md`](PROMPT.md) to install and test the kit. |

The coding keys assume a Maven / Spring Boot backend and an npm frontend; Java, Maven, Node and
Docker are whatever your project already uses.

## Install and run locally

**Prerequisites:** a Mac, the Stream Deck app, a Stream Deck Neo, Git, and for the coding keys a
project with a Maven backend folder and an npm frontend folder. `gh` is needed for the pull request
key.

**With Claude Code:** open this folder in Claude Code and say **"Follow PROMPT.md."** It asks for
the five settings, checks the folders and the IDE exist, shows the plan, installs to
`~/StreamDeck`, runs the health check and git pull, and walks you through building the pages. It
asks before overwriting anything.

**By hand:**

1. Copy `scripts/` to `~/StreamDeck/`.
2. Edit the five settings at the top of `~/StreamDeck/config.sh`: `PROJECT_DIR`, `BACKEND_DIR`,
   `FRONTEND_DIR`, `FRONTEND_SCRIPT` (`start` for Angular, `dev` for Next.js or Vite) and `IDE_APP`.
3. `chmod +x ~/StreamDeck/*.command`
4. If macOS blocks a script as downloaded: `xattr -dr com.apple.quarantine ~/StreamDeck`
5. Double-click a `.command` file to test it; it opens in Terminal.
6. In the Stream Deck app, make page 2 its own profile tied to the IDE and give each coding key
   **System > Open** pointed at its `.command` file. Key Logic can put git pull, push and open pull
   request on one key (press, double-press, hold).

**Uninstall:** delete the keys or profiles in the Stream Deck app, then move `~/StreamDeck` to the
Trash. Nothing else is installed.

## Testing and quality

There are no automated tests, no linter run and no CI. Every script passes `bash -n` (syntax
check); shellcheck has not been run yet.

Manual test log: run from Terminal on an Apple silicon Mac (macOS 27) on 2026-11-24, against a
project with a Maven `backend/` and a Next.js `frontend/`. Nothing has been run from the Stream
Deck itself yet.

| Key | Result |
|---|---|
| Health check | Works. Prints Java, Maven, Node and Angular CLI versions and whether Docker is running, then waits for Return. A broken JDK shows its own error, then "not found". |
| Git pull | Works. When the branch's remote is gone, git's message is shown and the window waits for Return; nothing changes. |
| Open project | Works for a missing IDE: says "App not found" and waits. Not yet tried with IntelliJ installed. |
| Run backend, Run frontend, Run tests | Not run yet (they start servers or a full test run). |
| Git push, Open pull request | Not run as a test on purpose: they act on the real repository. |

Fixes from that run: Open project now says when the IDE isn't installed instead of closing
silently, and `config.sh` gained `FRONTEND_SCRIPT`, because `npm start` only starts a dev server
for Angular; Next.js and Vite need `dev`.

## Services and terms

- **GitHub**, through the GitHub CLI, for the Open pull request key; your own Git remote for pull
  and push. Their terms apply to your use of them.
- **Elgato Stream Deck app** to run the keys.

Elgato and Stream Deck are trademarks of Corsair Memory, Inc. This project is not affiliated with,
sponsored or endorsed by Elgato or Corsair.

## Where to look

| Key or feature | Source |
|---|---|
| Settings, missing-folder check, Maven wrapper choice | [`scripts/config.sh`](scripts/config.sh) |
| Open project (IDE + Docker Desktop) | [`scripts/open-project.command`](scripts/open-project.command) |
| Run backend | [`scripts/run-backend.command`](scripts/run-backend.command) |
| Run frontend | [`scripts/run-frontend.command`](scripts/run-frontend.command) |
| Run tests | [`scripts/run-tests.command`](scripts/run-tests.command) |
| Git pull | [`scripts/git-pull.command`](scripts/git-pull.command) |
| Git push | [`scripts/git-push.command`](scripts/git-push.command) |
| Open pull request | [`scripts/open-pr.command`](scripts/open-pr.command) |
| Health check (spare key) | [`scripts/health-check.command`](scripts/health-check.command) |
| Start coding and Wind down routines (Mac and PC) | [`routines/`](routines/README.md) |
| PC gaming mode (Playnite and Stream Deck) | [`routines/README.md#gaming-mode-pc`](routines/README.md#gaming-mode-pc) |
| Claude Code setup | [`PROMPT.md`](PROMPT.md) |
| Pages 1 and 3, Dashboards key | Built in the Stream Deck app; no files in this repo |

## Limitations, what I learned, what's next

**Limitations**

- Not yet built or pressed on a Stream Deck; Run backend, Run frontend and Run tests have not been run.
- macOS only, and the coding keys assume Maven plus npm.
- No exported Stream Deck profiles: pages are described here and built by hand.
- No tests, no shellcheck run and no CI.
- Open pull request does not wait for Return, so a `gh` error may close with the window.
- The missing-folder message says "Edit scripts/config.sh", but the installed copy is `~/StreamDeck/config.sh`.

**What I learned**

- The Infobar is display-only and the Touch Points only change pages; neither can be given other jobs.
- Automatic profile switching only works while the Stream Deck app window is minimized.
- Key Logic (press, double-press, hold) is the cheapest way to fit more on eight keys.
- No plugin turned up for Notion, a Gmail unread count on macOS, Railway or Supabase.

Links: [Key Logic](https://www.elgato.com/explorer/products/stream-deck/key-logic-stream-deck/) ·
[Smart Profiles](https://www.elgato.com/us/en/explorer/products/stream-deck/smart-profiles-stream-deck/) ·
[Plugin SDK](https://docs.elgato.com/streamdeck/sdk/introduction/getting-started) ·
[Neo Infobar guide](https://docs.elgato.com/streamdeck/sdk/guides/neo-infobar)

**What's next**

- Build the pages on the device and finish the test log.
- Add shellcheck in a GitHub Actions workflow.
- **Status feed:** one small endpoint returns JSON (deploy state, unread count, tracker counts) and
  a JSON display plugin puts each field on its own key, coloured by value.
- **Infobar ticker:** a small custom plugin that rotates one line: next meeting, mail count, deploy state.
- **Windows versions** of the coding keys in PowerShell, kept in this repo.
- **Plugin pack:** curated profiles per use case (office, dev, gaming) built with the Stream Deck SDK.

## Licence

MIT. See [LICENSE](LICENSE).

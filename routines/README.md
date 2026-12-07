# Start coding and Wind down routines (Mac and PC)

Two one-press routines for the Stream Deck Neo (OpenDeck), one set for the Mac and one for the Windows PC.
They sit next to the scripts in `stream-deck-neo-kit` and reuse its `config.sh` on the Mac.

## What each routine does

**Start coding**

1. Turns on the "Coding Focus On" Shortcut (Mac) or mutes notification pop-ups (PC).
2. Sets the lights to the `work` scene through Voice Monkey and Alexa, if `urls.env` is filled in.
3. Keeps the computer awake for 3 hours (`caffeinate` on the Mac, a hidden keep-awake on the PC). Nothing in your power settings changes.
4. Closes the apps you list as distractions (none by default).
5. Fetches each project and reports what's ahead, behind or uncommitted. It never pulls.
6. Starts Docker and the `supabase-db` service from `docker-compose.yml`.
7. Opens the project in IntelliJ IDEA.
8. Opens Terminal (Mac) or Windows Terminal tabs in backend and frontend (PC). With `START_SERVERS` on, it starts the backend and `pnpm dev` too.
9. Opens localhost:3000 and the GitHub repo.

**Wind down**

1. For each project, lists uncommitted files, stashes and unpushed commits. It offers to stash (default no).
2. Offers to stop anything still listening on 8080 or 3000.
3. Stops the compose services (`docker compose stop`, data kept) and quits Docker.
4. Stops the keep-awake.
5. Quits IntelliJ IDEA and Postman.
6. Turns focus off, or puts notification pop-ups back how they were.
7. Sets the lights to `bedtime`.
8. Offers to sleep the display (Mac) or the PC.

### What it will never do

| Never | Why |
|---|---|
| `git pull`, `push`, `commit` or `reset` | Your branches only change when you change them. |
| Stash without a yes | Default answer is no, and a run from a button with no keyboard takes the default. |
| `docker compose down` | `stop` keeps containers and the database volume. |
| Print or pass the Voice Monkey URL on the command line | The URL holds your token. curl reads it from stdin. |
| Change power plans or Focus settings permanently | Keep-awake ends with the routine or after 3 hours. |

## Install

### Mac

The kit's scripts must already be in `~/StreamDeck` (see the main README's Quick start).

```
cd stream-deck-neo-kit/routines
bash mac/install.sh
```

It copies into `~/StreamDeck`, keeps an existing `routines.conf`, and asks before replacing anything you changed.
Settings live in `~/StreamDeck/routines.conf`. Folders come from the kit's `config.sh`.

### Windows

```
cd stream-deck-neo-kit\routines\windows
powershell -ExecutionPolicy Bypass -File .\Install.ps1
```

It copies into `%USERPROFILE%\StreamDeck`, keeps an existing `config.ps1` and unblocks the files.
Open `config.ps1` and check `$ProjectDir` first. It assumes `%USERPROFILE%\code\personal-web-app`.

## One-time setup

1. **Focus Shortcuts (Mac).** In the Shortcuts app make two Shortcuts with one "Set Focus" action each:
   - "Coding Focus On": turn the "Coding" Focus on until turned off.
   - "Coding Focus Off": turn it off.
   Use the same "Coding" Focus as the iPhone Shortcuts guide, with Share Across Devices on, so your phone follows. The routine skips this step with a warning until the Shortcuts exist.
   The iPhone guide's automation sets the lights to work when Coding turns on and chill when it turns off. At start that just repeats the Mac's work scene. At wind down the phone's chill can land after the Mac's bedtime. If that happens, either set `LIGHTS_WIND_DOWN_SCENE=""` and let the phone choose, or change the phone's "Coding off" automation to bedtime.
2. **Lights.** Copy `smart-home/urls.example` to `smart-home/urls.env` and paste a Voice Monkey trigger URL for `work` and `bedtime`. Each one starts an Alexa routine that sets the Govee bulbs. Leave a scene blank to skip it.
3. **Terminal closes cleanly (Mac).** Terminal > Settings > Profiles > Shell > "When the shell exits": choose "Close if the shell exited cleanly". Otherwise each run leaves a window open.
4. **First quit (Mac).** The first time Wind down quits an app, macOS asks to let Terminal control it. Allow it once.
5. **IntelliJ IDEA.** If it isn't installed, use `brew install --cask intellij-idea` (or JetBrains Toolbox). The routine warns and carries on until then. On the PC it searches Program Files, Toolbox and PATH; set `$IdePath` if it can't find it.
6. **Notifications (PC).** Muting uses the Windows notification setting and works on most Windows 10 and 11 builds. If pop-ups still show, use Focus assist from the taskbar.
7. **Docker Desktop (PC).** Quitting needs Docker Desktop 4.37 or later (`docker desktop stop`). Older versions get a warning to quit it from the tray.

## OpenDeck buttons

Use the **Run Command** action.

| Button | Mac command | PC command |
|---|---|---|
| Start coding | `open ~/StreamDeck/start-coding.command` | `cmd.exe /c start "" "%USERPROFILE%\StreamDeck\Start-Coding.cmd"` |
| Wind down | `open ~/StreamDeck/wind-down.command` | `cmd.exe /c start "" "%USERPROFILE%\StreamDeck\Wind-Down.cmd"` |

Suggested places: put Start coding on the Everyday page's Focus key, and add Wind down as the first step of the "End my day" Multi Action.
The PC command hasn't been tried on a real OpenDeck yet. If the key does nothing, try the full path in place of `%USERPROFILE%`.

A run with no warnings closes itself after 8 seconds. A run with warnings waits for Return so you can read them.

## Settings you'll most likely change

| Mac (`routines.conf`) | PC (`config.ps1`) | Default |
|---|---|---|
| `REPOS` | `$Repos` | personal-web-app, ledger-demo, fraud-scoring |
| `COMPOSE_SERVICES` | `$ComposeServices` | `supabase-db` |
| `START_SERVERS` | `$StartServers` | off |
| `KEEP_AWAKE_HOURS` | `$KeepAwakeHours` | 3 |
| `QUIT_AT_START` | `$CloseAtStart` | none |
| `QUIT_AT_WIND_DOWN` | `$CloseAtWindDown` | IntelliJ IDEA, Postman |
| `LIGHTS_START_SCENE` / `LIGHTS_WIND_DOWN_SCENE` | same names with `$` | work / bedtime |

## Known gap in the kit

`run-backend.command` doesn't load `backend/.env`, so the backend can start without the database password.
Prefer `backend/run-dev.sh`, which does. On the PC, `Run-Backend.ps1` loads `.env` into its own window only.

## Uninstall

Mac: delete `start-coding.command`, `wind-down.command`, `routines.conf`, `lib/routine-lib.sh` and `smart-home/` from `~/StreamDeck`, and `~/.stream-deck-routines`.
PC: delete the routine files from `%USERPROFILE%\StreamDeck` and `%LOCALAPPDATA%\StreamDeckRoutines`.

## Tests

- Mac: `bash tests/run-mac-tests.sh` runs both routines against stubbed apps, Docker and git. 37 of 37 pass, and shellcheck is clean.
- PC: the PowerShell scripts were reviewed line by line but not run, since no Windows machine was available. Run them once by hand before wiring the keys.

# Start coding: one key gets the PC ready for a session.
# Safe to press twice: each step checks first and skips what is already done.
# Never pulls, pushes, commits or deletes anything.
. (Join-Path $PSScriptRoot 'config.ps1')
. (Join-Path $PSScriptRoot 'RoutineLib.ps1')

Write-Host "Start coding: $(Get-Date -Format 'ddd MMM dd, HH:mm')"

Write-Step 'Notifications'
if ($MuteNotifications) { Set-Notifications $false } else { Write-Skip 'MuteNotifications is off' }

Write-Step 'Lights'
Invoke-Lights $LightsStartScene

Write-Step 'Keep awake'
Start-KeepAwake $KeepAwakeHours

if ($CloseAtStart.Count -gt 0) {
  Write-Step 'Close distractions'
  foreach ($name in $CloseAtStart) { Close-Program $name }
}

Write-Step 'Project'
$isRepo = $false
if (-not (Test-Path $ProjectDir)) {
  Write-Warn "ProjectDir not found: $ProjectDir (edit config.ps1)"
} elseif (-not (Test-Command 'git')) {
  Write-Warn 'git is not installed'
} else {
  & git -C $ProjectDir rev-parse --git-dir *> $null
  $isRepo = ($LASTEXITCODE -eq 0)
}
if ($isRepo) {
  $branch = (& git -C $ProjectDir rev-parse --abbrev-ref HEAD 2>$null)
  & git -C $ProjectDir fetch --quiet 2>$null
  if ($LASTEXITCODE -eq 0) {
    $counts = (& git -C $ProjectDir rev-list --left-right --count 'HEAD...@{u}' 2>$null)
    if ($LASTEXITCODE -eq 0 -and $counts) {
      $ahead, $behind = ($counts -split '\s+')
      Write-Ok "on ${branch}: $behind behind, $ahead ahead of its remote"
      if ($behind -ne '0') { Write-Host '  -> press Git pull to catch up' }
    } else {
      Write-Ok "on $branch (no remote branch to compare with)"
    }
  } else {
    Write-Warn "couldn't reach the remote; showing local state only (on $branch)"
  }
  $dirty = @(& git -C $ProjectDir status --porcelain 2>$null).Count
  if ($dirty -gt 0) { Write-Host "  $dirty file(s) changed since the last commit" }
}

Write-Step 'Docker and local services'
if ($ComposeServices.Count -eq 0) {
  Write-Skip 'ComposeServices is empty'
} elseif (Start-DockerDesktop) {
  $composeFile = Get-ComposeFile
  if (-not $composeFile) {
    Write-Skip "no compose file in $ProjectDir"
  } elseif (-not (Test-Path (Join-Path $ProjectDir '.env'))) {
    Write-Warn "no .env in $ProjectDir; copy .env.example to .env and fill it in first"
  } else {
    Push-Location $ProjectDir
    try {
      & docker compose -f $composeFile up -d @ComposeServices
      if ($LASTEXITCODE -eq 0) { Write-Ok "started: $($ComposeServices -join ', ')" }
      else { Write-Warn "docker compose couldn't start $($ComposeServices -join ', ')" }
    } finally { Pop-Location }
  }
}

Write-Step 'IDE'
$idea = Find-Idea
if ($idea) {
  if (Test-Path $ProjectDir) {
    Invoke-Step "opened $ProjectDir in IntelliJ IDEA" {
      Start-Process -FilePath $idea -ArgumentList "`"$ProjectDir`"" -ErrorAction Stop
    }
  } else {
    Invoke-Step 'opened IntelliJ IDEA' { Start-Process -FilePath $idea -ErrorAction Stop }
  }
} else {
  Write-Warn 'IntelliJ IDEA not found (winget install JetBrains.IntelliJIDEA.Ultimate), or set $IdePath in config.ps1'
}

Write-Step 'Terminals'
if (-not $OpenTerminal) {
  Write-Skip 'OpenTerminal is off'
} elseif (-not (Test-Path $BackendDir) -or -not (Test-Path $FrontendDir)) {
  Write-Warn "backend or frontend folder missing under $ProjectDir"
} elseif (-not (Test-Command 'wt')) {
  Write-Warn 'Windows Terminal (wt) not found; install it from the Microsoft Store'
} else {
  if ($StartServers) {
    $runBackend = Join-Path $PSScriptRoot 'Run-Backend.ps1'
    $tabs = "new-tab --title Backend -d `"$BackendDir`" powershell -NoExit -ExecutionPolicy Bypass -File `"$runBackend`" ; " +
            "new-tab --title Frontend -d `"$FrontendDir`" powershell -NoExit -Command $FrontendCommand"
  } else {
    $tabs = "new-tab --title Backend -d `"$BackendDir`" ; new-tab --title Frontend -d `"$FrontendDir`""
  }
  $what = if ($StartServers) { 'Terminal tabs started the backend and frontend' } else { 'Terminal tabs in backend and frontend' }
  Invoke-Step $what { Start-Process -FilePath 'wt' -ArgumentList $tabs -ErrorAction Stop }
}

Write-Step 'Pages'
if ($StartUrls.Count -gt 0) {
  foreach ($url in $StartUrls) { Invoke-Step $url { Start-Process $url -ErrorAction Stop } }
} else { Write-Skip 'no StartUrls' }

Complete-Routine 'Start coding'

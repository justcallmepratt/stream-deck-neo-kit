# Wind down: one key closes the coding day on the PC.
# Checks every repo for unsaved or unpushed work first, and only stashes when
# you say so. Never pushes, commits, deletes branches or removes Docker data.
. (Join-Path $PSScriptRoot 'config.ps1')
. (Join-Path $PSScriptRoot 'RoutineLib.ps1')

Write-Host "Wind down: $(Get-Date -Format 'ddd MMM dd, HH:mm')"

function Test-Repo([string]$Repo) {
  $name = Split-Path $Repo -Leaf
  if (-not (Test-Path $Repo)) { Write-Skip "${name}: not found ($Repo)"; return }
  & git -C $Repo rev-parse --git-dir *> $null
  if ($LASTEXITCODE -ne 0) { Write-Skip "${name}: not a git repo"; return }

  $branch = (& git -C $Repo rev-parse --abbrev-ref HEAD 2>$null)
  $dirty = @(& git -C $Repo status --porcelain 2>$null).Count
  $stashes = @(& git -C $Repo stash list 2>$null).Count
  $upstream = (& git -C $Repo rev-parse --abbrev-ref '@{u}' 2>$null)
  if ($LASTEXITCODE -eq 0 -and $upstream) {
    $ahead = [int](& git -C $Repo rev-list --count '@{u}..HEAD' 2>$null)
  } else {
    $upstream = $null
    $ahead = [int](& git -C $Repo rev-list --count HEAD 2>$null)
  }

  if ($dirty -eq 0 -and $ahead -eq 0) {
    Write-Ok "$name ($branch): clean and pushed"
  } else {
    Write-Host "  $name ($branch):" -ForegroundColor Yellow
    if ($dirty -gt 0) { Write-Host "    $dirty uncommitted file(s)" }
    if ($upstream -and $ahead -gt 0) { Write-Host "    $ahead commit(s) not pushed to $upstream (press Git push when ready)" }
    elseif (-not $upstream) { Write-Host "    no upstream branch set, so git can't tell what's pushed" }
    $script:Warnings++
  }
  if ($stashes -gt 0) { Write-Host "    $stashes older stash(es) waiting (git stash list)" }

  if ($dirty -gt 0) {
    if (Confirm-Step "Stash $name's changes for tomorrow?" 'n') {
      & git -C $Repo stash push --include-untracked -m "wind-down $(Get-Date -Format 'yyyy-MM-dd HH:mm')" *> $null
      if ($LASTEXITCODE -eq 0) { Write-Ok "stashed; bring it back with: git -C `"$Repo`" stash pop" }
      else { Write-Warn "stash failed in $name; your changes are untouched" }
    } else { Write-Host '    left as is' }
  }
}

function Stop-DevPort([int]$Port) {
  $owners = @(Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty OwningProcess -Unique)
  if ($owners.Count -eq 0) { Write-Skip "nothing listening on port $Port"; return }
  foreach ($id in $owners) {
    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
    if (-not $p) { continue }
    if ($p.ProcessName -match '^(com\.docker|docker|Docker|vpnkit|wslrelay)') {
      Write-Skip "port $Port belongs to Docker ($($p.ProcessName))"; continue
    }
    if (Confirm-Step "Stop $($p.ProcessName) (pid $id) on port ${Port}?" 'n') {
      try { Stop-Process -Id $id -ErrorAction Stop; Write-Ok "stopped $($p.ProcessName) on port $Port" }
      catch { Write-Warn "couldn't stop pid $id" }
    } else { Write-Host "  left $($p.ProcessName) running on port $Port" }
  }
}

Write-Step 'Unsaved work'
if (Test-Command 'git') { foreach ($r in $Repos) { Test-Repo $r } }
else { Write-Warn 'git is not installed' }

Write-Step 'Dev servers'
foreach ($port in $DevPorts) { Stop-DevPort $port }

Write-Step 'Local services'
$composeFile = Get-ComposeFile
if ($ComposeServices.Count -gt 0 -and $composeFile -and (Test-DockerUp)) {
  Push-Location $ProjectDir
  try {
    & docker compose -f $composeFile stop *> $null
    if ($LASTEXITCODE -eq 0) { Write-Ok "stopped the project's containers (data kept)" }
    else { Write-Warn 'docker compose stop failed' }
  } finally { Pop-Location }
} else { Write-Skip "Docker isn't running or there is nothing to stop" }
if ($QuitDockerAtWindDown) {
  if (Test-DockerUp) {
    & docker desktop stop *> $null
    if ($LASTEXITCODE -eq 0) { Write-Ok 'Docker Desktop stopped' }
    else { Write-Warn "docker desktop stop failed (needs Docker Desktop 4.37 or later); quit it from the tray" }
  } else { Write-Skip "Docker isn't running" }
}

Write-Step 'Keep awake'
Stop-KeepAwake

Write-Step 'Programs'
if ($CloseAtWindDown.Count -gt 0) { foreach ($name in $CloseAtWindDown) { Close-Program $name } }
else { Write-Skip 'no programs listed' }

Write-Step 'Notifications'
Set-Notifications $true

Write-Step 'Lights'
Invoke-Lights $LightsWindDownScene

if ($OfferSleep -and (Test-Interactive)) {
  Write-Step 'Sleep'
  if (Confirm-Step 'Put the PC to sleep now?' 'n') {
    Complete-Routine 'Wind down' -NoPause
    Add-Type -AssemblyName System.Windows.Forms
    if (-not [System.Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false)) {
      Write-Host 'Windows refused to sleep (some PCs only support it from the Start menu).'
      [void](Read-Host 'Press Enter to close')
    }
    exit 0
  }
}

Complete-Routine 'Wind down'

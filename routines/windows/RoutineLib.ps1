# Shared helpers for the Windows routines. Dot-sourced, not run.
# Written for Windows PowerShell 5.1 (built into Windows 10 and 11) and PowerShell 7.

$script:Warnings = 0
$script:StateDir = Join-Path $env:LOCALAPPDATA 'StreamDeckRoutines'
$script:KeepAwakePidFile = Join-Path $script:StateDir 'keep-awake.pid'
$script:ToastStateFile = Join-Path $script:StateDir 'toast-enabled.txt'
$script:ToastKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications'

function Write-Step([string]$Name) { Write-Host ''; Write-Host "== $Name ==" -ForegroundColor Cyan }
function Write-Ok([string]$Text)   { Write-Host "  ok: $Text" }
function Write-Skip([string]$Text) { Write-Host "  skipped: $Text" -ForegroundColor DarkGray }
function Write-Warn([string]$Text) { Write-Host "  ! $Text" -ForegroundColor Yellow; $script:Warnings++ }

function Test-Command([string]$Name) { [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

# Runs a script block and turns any error into a visible warning.
function Invoke-Step([string]$What, [scriptblock]$Action) {
  try { & $Action; Write-Ok $What }
  catch { Write-Warn "couldn't: $What ($($_.Exception.Message))" }
}

# git never stops to ask for a password or passphrase.
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$env:GIT_SSH_COMMAND = 'ssh -o BatchMode=yes -o ConnectTimeout=5'

function Test-Interactive {
  if ($env:ROUTINE_INTERACTIVE -eq '1') { return $true }
  if ($env:ROUTINE_INTERACTIVE -eq '0') { return $false }
  return [Environment]::UserInteractive -and -not [Console]::IsInputRedirected
}

# Ask "question" 'y'|'n' -> $true for yes. Non-interactive runs take the default.
function Confirm-Step([string]$Question, [string]$Default = 'n') {
  $hint = if ($Default -eq 'y') { '[Y/n]' } else { '[y/N]' }
  if (-not (Test-Interactive)) { return ($Default -eq 'y') }
  $answer = Read-Host "  $Question $hint"
  if ([string]::IsNullOrWhiteSpace($answer)) { $answer = $Default }
  return ($answer -match '^(y|yes)$')
}

function Invoke-Lights([string]$Scene) {
  if ([string]::IsNullOrWhiteSpace($Scene)) { Write-Skip 'no light scene set'; return }
  if ($Scene -notmatch '^[a-z0-9_]+$') { Write-Warn "lights: scene names use a-z, 0-9 and _ only"; return }
  $envFile = Join-Path $PSScriptRoot 'smart-home\urls.env'
  if (-not (Test-Path $envFile)) { Write-Skip 'no smart-home\urls.env yet'; return }
  $line = Get-Content $envFile | Where-Object { $_ -match "^$Scene=" } | Select-Object -Last 1
  $url = if ($line) { ($line -replace "^$Scene=", '').Trim().Trim('"', "'") } else { '' }
  if (-not $url) { Write-Skip "no URL for '$Scene' in urls.env"; return }
  if ($url -notmatch '^https://') { Write-Warn "lights: the URL for '$Scene' must start with https://"; return }
  # Windows PowerShell 5.1 can default to old TLS versions; add TLS 1.2.
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  try {
    # The URL carries the Voice Monkey token, so it is never printed.
    Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10 -Method Get -ErrorAction Stop | Out-Null
    Write-Ok "lights: $Scene"
  } catch {
    $reason = if ($_.Exception.Response) { "HTTP $([int]$_.Exception.Response.StatusCode)" } else { 'no answer' }
    Write-Warn "lights: Voice Monkey didn't accept '$Scene' ($reason; check urls.env)"
  }
}

function Test-DockerUp {
  if (-not (Test-Command 'docker')) { return $false }
  & docker info *> $null
  return ($LASTEXITCODE -eq 0)
}

function Start-DockerDesktop {
  if (Test-DockerUp) { Write-Ok 'Docker is running'; return $true }
  $exe = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
  if (-not (Test-Path $exe)) { Write-Warn 'Docker Desktop is not installed'; return $false }
  try { Start-Process -FilePath $exe -ErrorAction Stop }
  catch { Write-Warn "couldn't open Docker Desktop ($($_.Exception.Message))"; return $false }
  Write-Host -NoNewline '  starting Docker Desktop'
  $deadline = (Get-Date).AddSeconds($DockerWaitSeconds)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 3
    Write-Host -NoNewline '.'
    if (Test-DockerUp) { Write-Host ''; Write-Ok 'Docker is running'; return $true }
  }
  Write-Host ''
  Write-Warn "Docker didn't start within $DockerWaitSeconds s"
  return $false
}

function Get-ComposeFile {
  foreach ($f in 'compose.yaml', 'compose.yml', 'docker-compose.yaml', 'docker-compose.yml') {
    $p = Join-Path $ProjectDir $f
    if (Test-Path $p) { return $p }
  }
  return $null
}

function Find-Idea {
  if ($IdePath -and (Test-Path $IdePath)) { return $IdePath }
  $patterns = @(
    (Join-Path $env:ProgramFiles 'JetBrains\IntelliJ IDEA*\bin\idea64.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\IntelliJ IDEA*\bin\idea64.exe'),
    (Join-Path $env:LOCALAPPDATA 'JetBrains\Toolbox\apps\IDEA-U\*\*\bin\idea64.exe'),
    (Join-Path $env:LOCALAPPDATA 'JetBrains\Toolbox\apps\IDEA-C\*\*\bin\idea64.exe')
  )
  $found = Get-ChildItem -Path $patterns -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($found) { return $found.FullName }
  $cmd = Get-Command 'idea64.exe', 'idea.cmd' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd) { return $cmd.Source }
  return $null
}

# Asks a program to close its windows, so it can offer to save first.
function Close-Program([string]$Name) {
  $procs = @(Get-Process -Name $Name -ErrorAction SilentlyContinue)
  if ($procs.Count -eq 0) { Write-Skip "$Name isn't running"; return }
  $asked = $false
  foreach ($p in $procs) {
    if ($p.MainWindowHandle -ne 0) { [void]$p.CloseMainWindow(); $asked = $true }
  }
  if ($asked) { Write-Ok "asked $Name to close" }
  else { Write-Warn "$Name has no window to close; quit it yourself if you want it gone" }
}

# Keep-awake: a hidden PowerShell that holds the "system and display required"
# flag for N hours. Nothing in Power settings changes; ending the process ends it.
function Start-KeepAwake([int]$Hours) {
  if ($Hours -le 0) { Write-Skip 'KeepAwakeHours is 0'; return }
  if (Get-KeepAwakeProcess) { Write-Ok 'already keeping the PC awake'; return }
  New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null
  $body = @"
Add-Type -Namespace Routine -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
[Routine.Power]::SetThreadExecutionState([uint32]2147483651) | Out-Null
Start-Sleep -Seconds $($Hours * 3600)
"@
  $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($body))
  try {
    $p = Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -PassThru -ErrorAction Stop `
      -ArgumentList '-NoLogo', '-NoProfile', '-EncodedCommand', $encoded
    # Pid plus start time, so a reused pid never points at another PowerShell.
    Set-Content -Path $script:KeepAwakePidFile -Value "$($p.Id) $($p.StartTime.ToUniversalTime().Ticks)"
    Write-Ok "keeping the PC awake for $Hours h"
  } catch { Write-Warn "couldn't start keep-awake ($($_.Exception.Message))" }
}

function Get-KeepAwakeProcess {
  if (-not (Test-Path $script:KeepAwakePidFile)) { return $null }
  $saved = (Get-Content $script:KeepAwakePidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
  if ($saved -notmatch '^(\d+) (\d+)$') { return $null }
  $p = Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
  if ($p -and $p.ProcessName -eq 'powershell' -and
      $p.StartTime.ToUniversalTime().Ticks -eq [long]$Matches[2]) { return $p }
  return $null
}

function Stop-KeepAwake {
  $p = Get-KeepAwakeProcess
  if ($p) { Invoke-Step 'stopped keeping the PC awake' { Stop-Process -Id $p.Id -Force -ErrorAction Stop } }
  else { Write-Skip 'nothing was keeping the PC awake' }
  Remove-Item $script:KeepAwakePidFile -ErrorAction SilentlyContinue
}

# Notification pop-ups. Windows has no supported command for Do Not Disturb;
# this is the per-user switch for toast pop-ups. Best effort: test it once.
function Set-Notifications([bool]$On) {
  New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null
  if (-not $On) {
    $current = (Get-ItemProperty -Path $script:ToastKey -Name ToastEnabled -ErrorAction SilentlyContinue).ToastEnabled
    if ($null -eq $current) { $current = 1 }
    if (-not (Test-Path $script:ToastStateFile)) { Set-Content $script:ToastStateFile $current }
    Invoke-Step 'notification pop-ups muted' {
      Set-ItemProperty -Path $script:ToastKey -Name ToastEnabled -Value 0 -Type DWord -ErrorAction Stop
    }
  } else {
    $restore = 1
    if (Test-Path $script:ToastStateFile) {
      $saved = Get-Content $script:ToastStateFile | Select-Object -First 1
      if ($saved -match '^[01]$') { $restore = [int]$saved }
      Remove-Item $script:ToastStateFile
    } else { Write-Skip 'notifications were not muted by Start coding'; return }
    Invoke-Step 'notification pop-ups back to how they were' {
      Set-ItemProperty -Path $script:ToastKey -Name ToastEnabled -Value $restore -Type DWord -ErrorAction Stop
    }
  }
}

function Complete-Routine([string]$Name, [switch]$NoPause) {
  Write-Host ''
  if ($NoPause) {
    Write-Host "$Name done ($($script:Warnings) warning(s))."
  } elseif ($script:Warnings -eq 0) {
    Write-Host "$Name done." -ForegroundColor Green
    if (Test-Interactive) { Write-Host 'Closing in 8 s.'; Start-Sleep -Seconds 8 }
  } else {
    Write-Host "$Name done with $($script:Warnings) warning(s); see the ! lines above." -ForegroundColor Yellow
    if (Test-Interactive) { [void](Read-Host 'Press Enter to close') }
  }
}

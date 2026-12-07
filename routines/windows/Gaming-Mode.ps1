# Gaming mode: sets up the PC for a game, then puts everything back.
#
#   Gaming-Mode.ps1 -Action Start [-GameName <name>] [-InstallDir <path>] [-FromPlaynite] [-Quiet]
#   Gaming-Mode.ps1 -Action Stop  [-GameName <name>] [-FromPlaynite] [-Quiet]
#
# Start: lights to the gaming scene, headset as the default playback device,
# optional High performance power plan, Google Drive closed, chosen programs
# closed. Stop: puts back what Start changed, from what Start saved, then sets
# the after-gaming light scene.
#
# Playnite runs it on game start and exit (see README); the Gaming on and
# Gaming off Stream Deck keys run it by hand. Windows PowerShell 5.1 and 7.
# It changes nothing that Stop can't put back, and it never deletes your files.
# Exit code: 0 when every step worked, 1 when any step warned.
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][ValidateSet('Start', 'Stop')][string]$Action,
  [string]$GameName = $env:GAMING_MODE_GAME,
  [string]$InstallDir = $env:GAMING_MODE_DIR,
  [string]$GameId = $env:GAMING_MODE_ID,
  [switch]$FromPlaynite,
  [switch]$Quiet
)

# ---- log first, so even a broken config leaves a trace --------------------

$StateDirPath = Join-Path $env:LOCALAPPDATA 'StreamDeckRoutines'
$LogFile = Join-Path $StateDirPath "gaming-mode-$($Action.ToLower()).log"
$transcribing = $false
if ($Quiet) {
  try {
    New-Item -ItemType Directory -Force -Path $StateDirPath -ErrorAction Stop | Out-Null
    # Keep the log small: start over once it passes 256 KB.
    if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 256KB) { Remove-Item $LogFile -ErrorAction SilentlyContinue }
    Start-Transcript -Path $LogFile -Append -ErrorAction Stop | Out-Null
    $transcribing = $true
  } catch {
    try { Start-Transcript -Path (Join-Path $StateDirPath "gaming-mode-$PID.log") -ErrorAction Stop | Out-Null; $transcribing = $true } catch { }
  }
  Write-Host "---- $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Action $GameName"
}

function Exit-GamingMode([int]$Code) {
  if ($transcribing) { try { Stop-Transcript | Out-Null } catch { } }
  exit $Code
}

try { . (Join-Path $PSScriptRoot 'RoutineLib.ps1') }
catch { Write-Host "Gaming mode: couldn't load RoutineLib.ps1 ($($_.Exception.Message))"; Exit-GamingMode 1 }

$configFile = Join-Path $PSScriptRoot 'gaming-mode.config.ps1'
if (Test-Path $configFile) {
  try { . $configFile }
  catch { Write-Warn "couldn't read gaming-mode.config.ps1 ($($_.Exception.Message)); using the defaults" }
}
# Defaults for any setting missing from an older or broken config file.
if ($null -eq $GamingModeGames) { $GamingModeGames = @('Destiny 2*', 'Warframe*') }
if ($null -eq $GamingLightsScene) { $GamingLightsScene = 'gaming' }
if ($null -eq $AfterGamingLightsScene) { $AfterGamingLightsScene = 'chill' }
if ($null -eq $HeadsetName) { $HeadsetName = '' }
if ($null -eq $PauseGoogleDrive) { $PauseGoogleDrive = $true }
if ($null -eq $SwitchPowerPlan) { $SwitchPowerPlan = $false }
if ($null -eq $CloseAtGameStart) { $CloseAtGameStart = @() }

$StateFile = Join-Path $StateDirPath 'gaming-mode.json'
# One marker per game, named after Playnite's game id (letters, digits, dashes).
$safeId = ($GameId -replace '[^A-Za-z0-9-]', '')
if (-not $safeId) { $safeId = 'game' }
$RequestFile = Join-Path $StateDirPath "gaming-mode-$safeId.requested"
$HighPerformanceGuid = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$GuidPattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'

# ---- saved state ---------------------------------------------------------

function Read-GamingState {
  if (-not (Test-Path $StateFile)) { return $null }
  try { return (Get-Content $StateFile -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop) }
  catch {
    Write-Warn "the saved gaming state is unreadable ($($_.Exception.Message)); check audio, power plan and Google Drive yourself"
    return $null
  }
}

# Written to a temp file and moved into place, so a crash never leaves half a file.
function Save-GamingState($State) {
  New-Item -ItemType Directory -Force -Path $StateDirPath -ErrorAction Stop | Out-Null
  $tmp = "$StateFile.tmp"
  $State | ConvertTo-Json | Set-Content -Path $tmp -Encoding UTF8 -ErrorAction Stop
  Move-Item -Path $tmp -Destination $StateFile -Force -ErrorAction Stop
}

function ConvertTo-StateTable($Object) {
  $table = [ordered]@{ startedAt = $null; games = 0; audioDeviceId = $null; powerPlan = $null; googleDrivePath = $null }
  if ($Object) { foreach ($key in @($table.Keys)) { if ($null -ne $Object.$key) { $table[$key] = $Object.$key } } }
  return $table
}

# True when the saved state is left over: from before the last restart, or
# more than 12 hours old (Fast Startup doesn't reset the boot time, and a
# missed exit script would otherwise keep gaming mode "on" forever).
function Test-StateStale($State) {
  try {
    $started = if ($State.startedAt -is [datetime]) { $State.startedAt }
      else { [datetime]::Parse([string]$State.startedAt, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind) }
  } catch { return $true }
  if ($started -lt (Get-Date).AddHours(-12)) { return $true }
  try { return ($started -lt (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime) }
  catch { return $false }
}

# ---- game filter ---------------------------------------------------------

function Test-GameWanted([string]$Name) {
  if ([string]::IsNullOrWhiteSpace($Name)) { return $true }   # run by hand
  if (@($GamingModeGames).Count -eq 0) { return $true }
  foreach ($pattern in $GamingModeGames) { if ($Name -like $pattern) { return $true } }
  return $false
}

# ---- tray message for hidden runs ----------------------------------------

function Show-TrayMessage([string]$Text) {
  try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
    $icon = New-Object System.Windows.Forms.NotifyIcon
    $icon.Icon = [System.Drawing.SystemIcons]::Warning
    $icon.Visible = $true
    $icon.ShowBalloonTip(10000, 'Gaming mode', $Text, [System.Windows.Forms.ToolTipIcon]::Warning)
    Start-Sleep -Seconds 6
    $icon.Dispose()
  } catch { Write-Host "  (couldn't show a tray message: $($_.Exception.Message))" }
}

# ---- audio ---------------------------------------------------------------

function Test-AudioModule {
  if (Get-Command 'Get-AudioDevice' -ErrorAction SilentlyContinue) { return $true }
  try { Import-Module AudioDeviceCmdlets -ErrorAction Stop; return $true }
  catch { $script:AudioModuleError = $_.Exception.Message; return $false }
}

# Changes the default device only, so a separate communications device (for
# Discord, say) stays as it was. -DefaultOnly needs AudioDeviceCmdlets 3.1+.
function Set-DefaultPlayback([string]$Id) {
  if ((Get-Command 'Set-AudioDevice').Parameters.ContainsKey('DefaultOnly')) {
    Set-AudioDevice -ID $Id -DefaultOnly -ErrorAction Stop | Out-Null
  } else {
    Set-AudioDevice -ID $Id -ErrorAction Stop | Out-Null
  }
}

function Switch-ToHeadset {
  if ([string]::IsNullOrWhiteSpace($HeadsetName)) { Write-Skip 'no HeadsetName set'; return $null }
  if (-not (Test-AudioModule)) {
    Write-Warn "audio: AudioDeviceCmdlets isn't available ($script:AudioModuleError), so the playback device stays as it is (see README)"
    return $null
  }
  try {
    $current = Get-AudioDevice -Playback -ErrorAction Stop
    $candidates = @(Get-AudioDevice -List -ErrorAction Stop |
      Where-Object { $_.Type -eq 'Playback' -and $_.Name -like "*$HeadsetName*" })
    if ($candidates.Count -eq 0) { Write-Warn "audio: no playback device named like '$HeadsetName' (is it plugged in?)"; return $null }
    if ($candidates.Count -gt 1) { Write-Warn "audio: more than one device matches '$HeadsetName'; make HeadsetName more specific"; return $null }
    if ($current.ID -eq $candidates[0].ID) { Write-Ok "audio: already on $($candidates[0].Name)"; return $null }
    Set-DefaultPlayback $candidates[0].ID
    Write-Ok "audio: switched to $($candidates[0].Name)"
    return [string]$current.ID
  } catch { Write-Warn "audio: couldn't switch device ($($_.Exception.Message))"; return $null }
}

# Returns $true when nothing is left to put back.
function Restore-Audio([string]$DeviceId) {
  if ([string]::IsNullOrWhiteSpace($DeviceId)) { Write-Skip 'audio was not changed'; return $true }
  if (-not (Test-AudioModule)) { Write-Warn "audio: AudioDeviceCmdlets isn't available ($script:AudioModuleError), so the old device was not put back"; return $false }
  try {
    $device = @(Get-AudioDevice -List -ErrorAction Stop | Where-Object { $_.ID -eq $DeviceId })
    if ($device.Count -eq 0) { Write-Warn 'audio: the previous playback device is gone (unplugged?); pick one in Settings > Sound'; return $true }
    Set-DefaultPlayback $DeviceId
    Write-Ok "audio: back to $($device[0].Name)"
    return $true
  } catch { Write-Warn "audio: couldn't put the previous device back ($($_.Exception.Message))"; return $false }
}

# ---- power plan ----------------------------------------------------------

function Get-ActivePowerPlan {
  $out = (& powercfg.exe /getactivescheme 2>&1) | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -notmatch $GuidPattern) { return $null }
  return $Matches[0].ToLower()
}

function Switch-PowerPlan {
  if (-not $SwitchPowerPlan) { Write-Skip 'power plan switching is off (SwitchPowerPlan)'; return $null }
  $current = Get-ActivePowerPlan
  if (-not $current) { Write-Warn "power: couldn't read the active plan; left as it is"; return $null }
  if ($current -eq $HighPerformanceGuid) { Write-Ok 'power: already on High performance'; return $null }
  $out = (& powercfg.exe /setactive $HighPerformanceGuid 2>&1) | Out-String
  if ($LASTEXITCODE -ne 0) {
    Write-Warn "power: couldn't switch to High performance ($($out.Trim())); some Windows editions hide it"
    return $null
  }
  Write-Ok 'power: High performance'
  return $current
}

function Restore-PowerPlan([string]$Guid) {
  if ([string]::IsNullOrWhiteSpace($Guid)) { Write-Skip 'power plan was not changed'; return $true }
  if ($Guid -notmatch "^$GuidPattern$") { Write-Warn 'power: the saved plan is not valid; pick one in Control Panel > Power Options'; return $true }
  $plans = (& powercfg.exe /list 2>&1) | Out-String
  if ($LASTEXITCODE -eq 0 -and $plans -notmatch [regex]::Escape($Guid)) {
    Write-Warn 'power: the previous plan no longer exists; pick one in Control Panel > Power Options'
    return $true
  }
  $out = (& powercfg.exe /setactive $Guid 2>&1) | Out-String
  if ($LASTEXITCODE -eq 0) { Write-Ok 'power: back to the previous plan'; return $true }
  Write-Warn "power: couldn't put the previous plan back ($($out.Trim())); pick it in Control Panel > Power Options"
  return $false
}

# ---- Google Drive --------------------------------------------------------

# Letters of Drive for desktop's virtual drive. $null means "couldn't tell".
function Get-GoogleDriveLetters {
  try {
    return @([IO.DriveInfo]::GetDrives() |
      Where-Object { $_.IsReady -and $_.VolumeLabel -eq 'Google Drive' } |
      ForEach-Object { $_.Name.Substring(0, 1) })
  } catch { return $null }
}

function Find-DriveExe {
  $root = Join-Path $env:ProgramFiles 'Google\Drive File System'
  $found = Get-ChildItem -Path (Join-Path $root '*\GoogleDriveFS.exe') -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($found) { return $found.FullName }
  return $null
}

function Stop-GoogleDrive {
  if (-not $PauseGoogleDrive) { Write-Skip 'Google Drive is left running (PauseGoogleDrive)'; return $null }
  $procs = @(Get-Process -Name 'GoogleDriveFS' -ErrorAction SilentlyContinue)
  if ($procs.Count -eq 0) { Write-Skip "Google Drive isn't running"; return $null }
  if (-not [string]::IsNullOrWhiteSpace($InstallDir)) {
    $letters = Get-GoogleDriveLetters
    if ($null -eq $letters) { Write-Warn "couldn't check whether the game is on Google Drive, so Drive keeps running"; return $null }
    foreach ($letter in $letters) {
      if ($InstallDir -like "$($letter):*") { Write-Skip 'the game is on Google Drive, so Drive keeps running'; return $null }
    }
  }
  $path = ($procs | Where-Object { $_.Path } | Select-Object -First 1).Path
  if (-not $path) { $path = 'unknown' }
  $procs | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
  $left = @(Get-Process -Name 'GoogleDriveFS' -ErrorAction SilentlyContinue)
  if ($left.Count -eq 0) { Write-Ok 'Google Drive closed until the game ends'; return $path }
  if ($left.Count -lt $procs.Count) {
    Write-Warn 'Google Drive only partly closed; it will be started again when the game ends'
    return $path
  }
  Write-Warn "couldn't close Google Drive; it keeps syncing"
  return $null
}

function Start-GoogleDrive([string]$SavedPath) {
  if ([string]::IsNullOrWhiteSpace($SavedPath)) { Write-Skip 'Google Drive was not closed by gaming mode'; return $true }
  # Drive updates itself into a new versioned folder, so prefer the newest one.
  $exe = Find-DriveExe
  if (-not $exe -and $SavedPath -ne 'unknown' -and (Test-Path $SavedPath)) { $exe = $SavedPath }
  # Nothing to retry later if Drive isn't installed any more.
  if (-not $exe) { Write-Warn "couldn't find Google Drive to start it again; open it from the Start menu"; return $true }
  # A partly closed Drive is stopped fully first, so it starts clean.
  Get-Process -Name 'GoogleDriveFS' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  try { Start-Process -FilePath $exe -ErrorAction Stop; Write-Ok 'Google Drive started again'; return $true }
  catch { Write-Warn "couldn't start Google Drive ($($_.Exception.Message)); open it from the Start menu"; return $false }
}

# ---- the two actions -----------------------------------------------------

function Invoke-SwitchSteps($State) {
  # A value saved earlier is the true "before" value, so it is never replaced.
  $audio = Switch-ToHeadset
  if (-not $State.audioDeviceId) { $State.audioDeviceId = $audio }
  Save-GamingState $State
  $plan = Switch-PowerPlan
  if (-not $State.powerPlan) { $State.powerPlan = $plan }
  Save-GamingState $State
  $drive = Stop-GoogleDrive
  if (-not $State.googleDrivePath) { $State.googleDrivePath = $drive }
  Save-GamingState $State
}

function Start-GamingMode {
  $saved = Read-GamingState
  $state = ConvertTo-StateTable $saved
  # games = 0 means only leftovers from a failed put-back: start fresh, keeping
  # the saved "before" values.
  if ($saved -and [int]$state.games -gt 0 -and -not (Test-StateStale $saved)) {
    # Already on: a second game, or Gaming on pressed first. Count it, so the
    # first game to close doesn't switch everything back under the other.
    $state.games = [int]$state.games + 1
    try { Save-GamingState $state } catch { Write-Warn "couldn't save the gaming state ($($_.Exception.Message))" }
    Write-Step 'Gaming mode is already on'
    Invoke-Lights $GamingLightsScene
    return
  }
  if ($saved -and [int]$state.games -gt 0) {
    Write-Warn 'gaming mode was left on from an earlier session; it will still put back the settings saved then'
  }
  $state.games = 0
  Write-Step "Gaming mode on$(if ($GameName) { ": $GameName" })"
  $state.startedAt = (Get-Date).ToString('o')
  $state.games = [int]$state.games + 1
  # Save before changing anything; if that fails, change nothing.
  try { Save-GamingState $state }
  catch { Write-Warn "couldn't save the gaming state ($($_.Exception.Message)), so nothing was changed"; return }

  Invoke-Lights $GamingLightsScene
  try { Invoke-SwitchSteps $state }
  catch { Write-Warn "couldn't save the gaming state partway ($($_.Exception.Message)); press Gaming off when you're done" }
  if (@($CloseAtGameStart).Count -eq 0) { Write-Skip 'no programs to close (CloseAtGameStart)' }
  foreach ($name in $CloseAtGameStart) { Close-Program $name }
}

function Stop-GamingMode([bool]$All) {
  $saved = Read-GamingState
  if (-not $saved) {
    if ($FromPlaynite) { Write-Host 'Gaming mode was not on; nothing changed.'; return }
    Write-Step 'Gaming mode off'
    Write-Skip 'gaming mode was not on, so there is nothing to put back'
    Invoke-Lights $AfterGamingLightsScene
    return
  }
  $state = ConvertTo-StateTable $saved
  if (-not $All -and [int]$state.games -gt 1) {
    $state.games = [int]$state.games - 1
    try { Save-GamingState $state } catch { Write-Warn "couldn't save the gaming state ($($_.Exception.Message))" }
    Write-Host "Gaming mode stays on: $($state.games) game(s) still running."
    return
  }
  Write-Step 'Gaming mode off'
  if (Restore-Audio ([string]$state.audioDeviceId)) { $state.audioDeviceId = $null }
  if (Restore-PowerPlan ([string]$state.powerPlan)) { $state.powerPlan = $null }
  if (Start-GoogleDrive ([string]$state.googleDrivePath)) { $state.googleDrivePath = $null }
  if ($state.audioDeviceId -or $state.powerPlan -or $state.googleDrivePath) {
    # Keep what couldn't be put back, so the next Gaming off tries again.
    # games = 0: gaming mode is off, and the next Start switches things again.
    $state.games = 0
    try { Save-GamingState $state } catch { Write-Warn "couldn't save what is left to put back ($($_.Exception.Message))" }
    Write-Warn 'some settings were not put back; press Gaming off to try again'
  } else {
    try { Remove-Item $StateFile -ErrorAction Stop }
    catch { Write-Warn "couldn't clear the saved gaming state ($($_.Exception.Message)); delete $StateFile" }
  }
  Invoke-Lights $AfterGamingLightsScene
}

# ---- main ----------------------------------------------------------------

if (-not (Test-GameWanted $GameName)) {
  if ($FromPlaynite) { Remove-Item $RequestFile -ErrorAction SilentlyContinue }
  Write-Host "Gaming mode: '$GameName' is not in GamingModeGames; nothing changed."
  Exit-GamingMode 0
}

# One run at a time. Playnite starts the two runs without waiting, so a game
# that closes quickly can start Stop before Start has finished.
$mutex = New-Object System.Threading.Mutex($false, 'Local\StreamDeckGamingMode')
$haveLock = $false
try {
  try { $haveLock = $mutex.WaitOne([TimeSpan]::FromSeconds(120)) }
  catch [System.Threading.AbandonedMutexException] { $haveLock = $true }
  if (-not $haveLock) {
    Write-Warn 'another gaming mode run was still going after 2 minutes, so nothing changed; press Gaming off when you are done'
  } elseif ($Action -eq 'Start') {
    # Playnite's before-game script leaves a request file. If the game's exit
    # already removed it, the game is over: don't switch gaming mode on.
    if ($FromPlaynite -and -not (Test-Path $RequestFile)) {
      Write-Host 'Gaming mode: the game already closed; nothing changed.'
    } else {
      Start-GamingMode
      Remove-Item $RequestFile -ErrorAction SilentlyContinue
    }
  } else {
    # If this game's marker is still there, its Start hasn't run: the game
    # closed first. Removing the marker tells that Start to do nothing, and
    # this Stop leaves alone a gaming mode that another game switched on.
    $pending = $FromPlaynite -and (Test-Path $RequestFile)
    if ($FromPlaynite) { Remove-Item $RequestFile -ErrorAction SilentlyContinue }
    if ($pending) { Write-Host 'Gaming mode: the game closed before gaming mode started; nothing changed.' }
    else { Stop-GamingMode (-not $FromPlaynite) }
  }
} finally {
  if ($haveLock) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
}

Complete-Routine "Gaming mode $($Action.ToLower())" -NoPause:$Quiet
if ($Quiet -and $script:Warnings -gt 0) {
  Show-TrayMessage "Gaming mode $($Action.ToLower()) had $($script:Warnings) warning(s). See $LogFile"
}
Exit-GamingMode ([int]($script:Warnings -gt 0))

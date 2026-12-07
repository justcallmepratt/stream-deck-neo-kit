# Paste into Playnite > Settings > Scripts > "Execute before starting a game".
# Starts gaming mode in a hidden window so Playnite and the game don't wait.
# Assumes Install.ps1's default folder, %USERPROFILE%\StreamDeck.
$gm = Join-Path $env:USERPROFILE 'StreamDeck\Gaming-Mode.ps1'
if (Test-Path $gm) {
  try {
    # A quick marker, written before the game starts: if the game closes
    # before gaming mode has switched on, the exit script removes it and
    # gaming mode stays off.
    $stateDir = Join-Path $env:LOCALAPPDATA 'StreamDeckRoutines'
    New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
    Set-Content -Path (Join-Path $stateDir "gaming-mode-$($Game.Id).requested") -Value $Game.Name
    # Passed through the environment, so names with quotes or spaces stay intact.
    $env:GAMING_MODE_GAME = $Game.Name
    $env:GAMING_MODE_DIR = $Game.InstallDirectory
    $env:GAMING_MODE_ID = [string]$Game.Id
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
      '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass',
      '-File', "`"$gm`"", '-Action', 'Start', '-FromPlaynite', '-Quiet')
  } catch {
    if ($__logger) { $__logger.Error("Gaming mode didn't start: $($_.Exception.Message)") }
  }
} elseif ($__logger) {
  $__logger.Warn("Gaming mode: $gm not found; run Install.ps1")
}

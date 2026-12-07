# Paste into Playnite > Settings > Scripts > "Execute after exiting a game".
# Puts back what gaming mode changed, in a hidden window.
# Assumes Install.ps1's default folder, %USERPROFILE%\StreamDeck.
$gm = Join-Path $env:USERPROFILE 'StreamDeck\Gaming-Mode.ps1'
if (Test-Path $gm) {
  try {
    # Lets gaming mode ignore games that aren't in GamingModeGames.
    $env:GAMING_MODE_GAME = $Game.Name
    $env:GAMING_MODE_DIR = $Game.InstallDirectory
    $env:GAMING_MODE_ID = [string]$Game.Id
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
      '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass',
      '-File', "`"$gm`"", '-Action', 'Stop', '-FromPlaynite', '-Quiet')
  } catch {
    if ($__logger) { $__logger.Error("Gaming mode didn't stop: $($_.Exception.Message)") }
  }
} elseif ($__logger) {
  $__logger.Warn("Gaming mode: $gm not found; run Install.ps1")
}

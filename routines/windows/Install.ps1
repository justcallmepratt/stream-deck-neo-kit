# Copies the Windows routines into %USERPROFILE%\StreamDeck.
# Never overwrites your config.ps1, gaming-mode.config.ps1 or smart-home\urls.env; asks before replacing
# a routine script that differs. Changes no system settings.
param([string]$Destination = (Join-Path $HOME 'StreamDeck'))

New-Item -ItemType Directory -Force -Path (Join-Path $Destination 'smart-home') | Out-Null

function Copy-RoutineFile([string]$Relative) {
  $from = Join-Path $PSScriptRoot $Relative
  $to = Join-Path $Destination $Relative
  if ((Test-Path $to) -and ((Get-FileHash $from).Hash -ne (Get-FileHash $to).Hash)) {
    $answer = Read-Host "Replace $to with the new version? [y/N]"
    if ($answer -notmatch '^(y|yes)$') { Write-Host "kept $Relative"; return }
  }
  Copy-Item $from $to -Force
  Write-Host "installed $Relative"
}

foreach ($f in 'Start-Coding.ps1', 'Wind-Down.ps1', 'Run-Backend.ps1', 'RoutineLib.ps1',
               'Start-Coding.cmd', 'Wind-Down.cmd', 'smart-home\urls.example', 'smart-home\.gitignore',
               'Gaming-Mode.ps1', 'Gaming-On.cmd', 'Gaming-Off.cmd') {
  Copy-RoutineFile $f
}
if (Test-Path (Join-Path $Destination 'config.ps1')) {
  Write-Host 'kept your config.ps1 (compare with the new one for added settings)'
} else {
  Copy-Item (Join-Path $PSScriptRoot 'config.ps1') $Destination
  Write-Host 'installed config.ps1'
}
if (Test-Path (Join-Path $Destination 'gaming-mode.config.ps1')) {
  Write-Host 'kept your gaming-mode.config.ps1'
} else {
  Copy-Item (Join-Path $PSScriptRoot 'gaming-mode.config.ps1') $Destination
  Write-Host 'installed gaming-mode.config.ps1'
}
# Files copied from a download carry a "came from the internet" mark; clear it
# on these files only, so the .cmd wrappers can run them.
Get-ChildItem $Destination -Recurse -File | Unblock-File
Write-Host ''
Write-Host "Next: edit $Destination\config.ps1, then double-click Start-Coding.cmd to try it."

# Gaming mode settings. Install.ps1 copies this once and never overwrites it.
# Edit %USERPROFILE%\StreamDeck\gaming-mode.config.ps1 after installing.

# Games that switch gaming mode on when Playnite starts them. Wildcards work.
# Leave it empty, @(), to use gaming mode for every game Playnite starts.
# The Stream Deck keys ignore this list and always run.
$GamingModeGames = @('Destiny 2*', 'Warframe*')

# Light scenes from smart-home\urls.env (the same file the routines use).
# Leave one empty, '', to skip it.
$GamingLightsScene = 'gaming'
$AfterGamingLightsScene = 'chill'

# Playback device to switch to while playing: part of its name as shown in
# Settings > System > Sound. Needs the AudioDeviceCmdlets module (see README).
# Leave empty to skip.
$HeadsetName = 'HyperX Cloud Alpha'

# Close Google Drive while a game runs and start it again afterwards.
# Drive has no pause command, so this ends the app; syncing picks up where it
# left off when it starts again. Skipped when the game itself is on a Drive folder.
$PauseGoogleDrive = $true

# Switch to the High performance power plan while playing.
# Off by default: on a Ryzen 7 7800X3D, Balanced already boosts fully, and
# High performance mostly adds heat and idle power. Turn on to compare.
$SwitchPowerPlan = $false

# Programs to ask to close when a game starts, by process name without .exe,
# for example @('EpicGamesLauncher'). Never put the game's own launcher here.
$CloseAtGameStart = @()

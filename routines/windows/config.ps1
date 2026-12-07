# Settings for Start-Coding.ps1, Wind-Down.ps1 and Run-Backend.ps1.
# Edit these lines; the routine scripts need no changes.

# Where personal-web-app lives on this PC.
$ProjectDir  = Join-Path $HOME 'code\personal-web-app'
$BackendDir  = Join-Path $ProjectDir 'backend'
$FrontendDir = Join-Path $ProjectDir 'frontend'
$FrontendCommand = 'pnpm dev'          # Next.js dev server

# Repos the wind-down checks for unsaved and unpushed work.
$Repos = @(
  $ProjectDir,
  (Join-Path $HOME 'code\ledger-demo'),
  (Join-Path $HOME 'code\fraud-scoring')
)

# Full path to idea64.exe. Leave empty to find IntelliJ IDEA automatically.
$IdePath = ''
# Corretto 21 for Run-Backend.ps1. Leave empty to find it automatically.
$JavaHome = ''

# Docker Compose services to start for a session (empty = leave Docker alone).
$ComposeServices = @('supabase-db')
$DockerWaitSeconds = 120
$QuitDockerAtWindDown = $true

# Open Windows Terminal tabs in the backend and frontend folders at start.
$OpenTerminal = $true
# Also start the backend and frontend in those tabs.
$StartServers = $false
# Ports the wind-down offers to free (Spring Boot, Next.js).
$DevPorts = @(8080, 3000)

# Keep the PC awake for this many hours of a session (0 = off). Wind-down ends it early.
$KeepAwakeHours = 3

# Mute notification pop-ups while coding; wind-down turns them back on.
$MuteNotifications = $true

# Pages to open at start.
$StartUrls = @(
  'http://localhost:3000',
  'https://github.com/justcallmepratt/personal-web-app'
)

# Programs to close at start (distractions) and at wind-down, by process name
# as Task Manager's Details tab shows it, without .exe.
$CloseAtStart    = @()
$CloseAtWindDown = @('idea64', 'Postman')

# Light scenes, by name in smart-home\urls.env. Empty = skip the lights.
$LightsStartScene    = 'work'
$LightsWindDownScene = 'bedtime'

# At the end of wind-down, ask whether to put the PC to sleep.
$OfferSleep = $true

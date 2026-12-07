# Runs the Spring Boot backend the way backend/run-dev.sh does on the Mac:
# loads backend\.env into this window only, uses Corretto 21, starts mvnw.
. (Join-Path $PSScriptRoot 'config.ps1')

if (-not (Test-Path $BackendDir)) { Write-Host "BackendDir not found: $BackendDir (edit config.ps1)"; exit 1 }

$envFile = Join-Path $BackendDir '.env'
if (Test-Path $envFile) {
  foreach ($line in Get-Content $envFile) {
    if ($line -match '^\s*(#|$)') { continue }
    if ($line -match '^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') {
      $value = $Matches[2].Trim()
      if ($value.Length -ge 2 -and (($value[0] -eq '"' -and $value[-1] -eq '"') -or ($value[0] -eq "'" -and $value[-1] -eq "'"))) {
        $value = $value.Substring(1, $value.Length - 2)
      }
      [Environment]::SetEnvironmentVariable($Matches[1], $value, 'Process')
    }
  }
  Write-Host "Loaded backend\.env (values not shown)."
} else {
  Write-Host 'No backend\.env found; starting with defaults.'
}

$jdk = $JavaHome
if (-not $jdk) {
  $jdk = Get-ChildItem -Path (Join-Path $env:ProgramFiles 'Amazon Corretto\jdk21*') -Directory -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if ($jdk) { $env:JAVA_HOME = $jdk; Write-Host "JAVA_HOME = $jdk" }
else { Write-Host 'Corretto 21 not found; using whatever java is on PATH (winget install Amazon.Corretto.21.JDK).' }

Set-Location $BackendDir
& .\mvnw.cmd spring-boot:run

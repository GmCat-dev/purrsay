# Checks the Windows installer really works on a clean Windows machine: install silently, every program starts,
# the launcher starts the helper and opens the Edge window, Purrsay downloads its listening + voice files and
# really transcribes and reads back, other websites are refused, --stop works, uninstall removes the program.
# Usage: pwsh build/smoke-windows.ps1 dist/Purrsay-Windows-setup.exe
param([string]$Setup)
$ErrorActionPreference = 'Stop'
$Setup = (Resolve-Path $Setup).Path
$O = 'http://127.0.0.1:4230'
$app = "$env:LOCALAPPDATA\Programs\Purrsay"

Start-Process -Wait -FilePath $Setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
foreach ($f in 'Purrsay.exe', 'unins000.exe', 'runtime\node\node.exe', 'bin\whisper-cli.exe', 'bin\whisper-server.exe', 'bin\llama-server.exe', 'bin\piper\piper.exe', 'app\server.mjs') {
  if (!(Test-Path "$app\$f")) { throw "missing after install: $f" }
}
if (!(Test-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Purrsay.lnk")) { throw 'no Start menu entry' }
& "$app\runtime\node\node.exe" --version

foreach ($p in @(@('bin\whisper-cli.exe', '--help'), @('bin\whisper-server.exe', '--help'), @('bin\llama-server.exe', '--version'), @('bin\piper\piper.exe', '--version'))) {
  $r = Start-Process -FilePath "$app\$($p[0])" -ArgumentList $p[1] -Wait -PassThru -NoNewWindow -RedirectStandardOutput "$env:TEMP\o.txt" -RedirectStandardError "$env:TEMP\e.txt"
  if ($r.ExitCode -ne 0) { Get-Content "$env:TEMP\e.txt" -ErrorAction SilentlyContinue; throw "$($p[0]) did not start (exit $($r.ExitCode))" }
  "ok: $($p[0])"
}

Start-Process "$app\Purrsay.exe"
$s = $null
for ($i = 0; $i -lt 80 -and !$s; $i++) { try { $s = Invoke-RestMethod "$O/api/status" } catch { Start-Sleep -Milliseconds 500 } }
if (!$s) { Get-Content "$env:LOCALAPPDATA\Purrsay\server.log" -ErrorAction SilentlyContinue; throw 'the launcher did not start the helper' }
"status: $($s | ConvertTo-Json -Compress)"
$page = (Invoke-WebRequest -UseBasicParsing "$O/").Content
if ($page -notmatch '<title>Purrsay') { throw 'page missing' }

$code = try { (Invoke-WebRequest -UseBasicParsing -Method Post -Headers @{Origin = 'https://example.com'} -Body '{}' "$O/api/settings").StatusCode } catch { $_.Exception.Response.StatusCode.value__ }
if ($code -ne 403) { throw "other websites were not refused ($code)" }

Start-Sleep 4
$edge = Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -match 'Purrsay\\window' }
if (!$edge) { throw 'the Purrsay window (Edge) did not open' }
"window open: Edge with Purrsay's own profile"

# first-run download (listening + voices, about 760 MB), then a real transcription and read-back on Windows
Invoke-RestMethod -Method Post -Headers @{Origin = $O} -ContentType 'application/json' -Body '{"parts":["listen","voice"]}' "$O/api/setup" | Out-Null
for ($i = 0; $i -lt 360; $i++) {
  $st = Invoke-RestMethod "$O/api/setup"
  if (!$st.dl.running) { break }
  Start-Sleep 5
}
if ($st.dl.error) { throw "download failed: $($st.dl.error)" }
$s = Invoke-RestMethod "$O/api/status"
if (!$s.whisper -or !$s.piper) { throw "files missing after download: $($s | ConvertTo-Json -Compress)" }
$t = Invoke-RestMethod -Method Post -Headers @{Origin = $O} -ContentType 'audio/wav' -InFile 'build\fixtures\um.wav' "$O/api/transcribe?level=clean&engine=local"
"heard: $($t.raw)"
"tidied: $($t.text)"
if ($t.raw -notmatch 'store') { throw 'transcription did not work' }
if ($t.text -match '\bum\b') { throw 'tidy-up did not remove the um' }
Invoke-WebRequest -UseBasicParsing -Method Post -Headers @{Origin = $O} -ContentType 'application/json' -Body '{"text":"Hello from Purrsay on Windows."}' -OutFile "$env:TEMP\say.wav" "$O/api/speak"
if ((Get-Item "$env:TEMP\say.wav").Length -lt 20000) { throw 'read-back did not work' }
"read-back: $((Get-Item "$env:TEMP\say.wav").Length) bytes of audio"

Start-Process -Wait "$app\Purrsay.exe" -ArgumentList '--stop'
Start-Sleep 2
$alive = try { Invoke-RestMethod "$O/api/ping" | Out-Null; $true } catch { $false }
if ($alive) { throw 'helper still running after --stop' }
$edge | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep 2

Start-Process -Wait "$app\unins000.exe" -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
Start-Sleep 3
if (Test-Path "$app\Purrsay.exe") { throw 'uninstall left the program behind' }
if (!(Test-Path "$env:LOCALAPPDATA\Purrsay\models")) { throw 'uninstall deleted the downloaded files without asking' }
'WINDOWS SMOKE TEST PASSED'

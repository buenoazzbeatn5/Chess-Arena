$ErrorActionPreference = 'Stop'
try {
 Add-Type -AssemblyName System.Windows.Forms
 $p = New-Object System.Windows.Forms.OpenFileDialog
 $p.Title = 'Select installed Chess Arena executable'
 $p.Filter = 'Executable (*.exe)|*.exe'
 if ($p.ShowDialog() -ne 'OK') { return }
 $exe = $p.FileName
 $asar = Join-Path (Split-Path -Parent $exe) 'resources\app.asar'
 if (!(Test-Path -LiteralPath $asar)) { throw 'Select the installed game, not its installer.' }
 if (Get-Process | Where-Object {$_.Path -eq $exe}) { throw 'Close Chess Arena before updating.' }
 if (!(Get-Command npx.cmd -ErrorAction SilentlyContinue)) { throw 'Node.js is required.' }
 $tmp = Join-Path $env:TEMP ('arena-managed-' + [guid]::NewGuid())
 New-Item -ItemType Directory -Path $tmp | Out-Null
 $app = Join-Path $tmp 'app'
 & npx.cmd --yes @electron/asar@3.4.1 extract $asar $app
 if ($LASTEXITCODE -ne 0) { throw 'Extraction failed.' }
 $pkg = Get-Content (Join-Path $app 'package.json') -Raw | ConvertFrom-Json
 if ($pkg.name -ne 'chess-arena' -or $pkg.main -ne 'main.js') { throw 'Not the expected Chess Arena desktop shell.' }
 $base = 'https://raw.githubusercontent.com/buenoazzbeatn5/Chess-Arena/9fd9ffe26397d98b777a8d6ba8fafa38fdb5c4c1/desktop/'
 foreach ($entry in @(@{remote='managed-main.js';local='main.js'},@{remote='managed-preload.js';local='preload.js'},@{remote='index.html';local='index.html'})) {
  Invoke-WebRequest -UseBasicParsing -Uri ($base+$entry.remote) -OutFile (Join-Path $app $entry.local)
 }
 $save = Join-Path $env:APPDATA 'ChessArena\progress.json'
 $stamp = Get-Date -Format yyyyMMdd-HHmmss
 if (Test-Path -LiteralPath $save) { Copy-Item -LiteralPath $save -Destination "$save.before-managed-$stamp.bak" }
 $packed = Join-Path $tmp 'new.asar'
 & npx.cmd --yes @electron/asar@3.4.1 pack $app $packed
 if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $packed)) { throw 'Packaging failed.' }
 $backup = "$asar.before-managed-$stamp.bak"
 Copy-Item -LiteralPath $asar -Destination $backup
 try {
  Copy-Item -LiteralPath $packed -Destination $asar -Force
  if ((Get-FileHash $packed).Hash -ne (Get-FileHash $asar).Hash) { throw 'Verification failed.' }
 } catch { Copy-Item -LiteralPath $backup -Destination $asar -Force; throw }
 Write-Host "SUCCESS: V10.7 managed desktop installed. Backup: $backup" -ForegroundColor Green
 Start-Process -FilePath $exe
} catch { Write-Host $_.Exception.Message -ForegroundColor Red }
finally { Read-Host 'Press Enter to close' }

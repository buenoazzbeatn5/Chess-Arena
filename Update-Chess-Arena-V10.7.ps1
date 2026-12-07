$ErrorActionPreference = 'Stop'
try {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    $picker.Title = 'Select your installed Chess Arena EXE'
    $picker.Filter = 'Executable (*.exe)|*.exe'

    if ($picker.ShowDialog() -ne 'OK') { return }

    $exe = $picker.FileName
    $root = Split-Path -Parent $exe
    $asar = Join-Path $root 'resources\app.asar'

    if (!(Test-Path -LiteralPath $asar)) {
        throw 'Select the installed game EXE, not the installer.'
    }

    if (!(Get-Command npx.cmd -ErrorAction SilentlyContinue)) {
        throw 'Node.js is required.'
    }

    if (Get-Process | Where-Object { $_.Path -eq $exe }) {
        throw 'Close Chess Arena first.'
    }

    $tmp = Join-Path $env:TEMP ('arena107-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null

    $url = 'https://raw.githubusercontent.com/buenoazzbeatn5/Chess-Arena/a3454026f77c552be0e90518375b553c6440d2f7/desktop/index.html'

    Write-Host '[1/5] Downloading V10.7...'
    $html = Join-Path $tmp 'index.html'
    Invoke-WebRequest -Uri $url -OutFile $html -UseBasicParsing

    if ((Get-Item $html).Length -lt 500000 -or
        !(Select-String -Path $html -Pattern '10.7' -Quiet)) {
        throw 'Downloaded file failed verification.'
    }

    Write-Host '[2/5] Extracting existing game...'
    $app = Join-Path $tmp 'app'
    & npx.cmd --yes @electron/asar extract $asar $app
    if ($LASTEXITCODE -ne 0) { throw 'Extraction failed.' }

    $target = Join-Path $app 'index.html'
    if (!(Test-Path $target)) {
        throw 'Unexpected game folder structure.'
    }

    Write-Host '[3/5] Installing V10.7 game code...'
    Copy-Item $html $target -Force

    Write-Host '[4/5] Rebuilding and backing up...'
    $packed = Join-Path $tmp 'app.asar'
    & npx.cmd --yes @electron/asar pack $app $packed
    if ($LASTEXITCODE -ne 0 -or !(Test-Path $packed)) {
        throw 'Packaging failed.'
    }

    $backup = "$asar.v101-$(Get-Date -Format yyyyMMdd-HHmmss).bak"
    Copy-Item $asar $backup
    try {
        Copy-Item $packed $asar -Force
        if ((Get-FileHash $packed).Hash -ne (Get-FileHash $asar).Hash) {
            throw 'Installed archive verification failed.'
        }
    } catch {
        Copy-Item $backup $asar -Force
        throw
    }

    Write-Host '[5/5] SUCCESS: V10.7 installed!' -ForegroundColor Green
    Write-Host "Backup: $backup"
    Start-Process -FilePath $exe
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
}

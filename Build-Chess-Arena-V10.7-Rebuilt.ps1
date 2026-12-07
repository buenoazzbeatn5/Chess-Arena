$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    $picker.Title = 'Select your complete Arena107Full ZIP'
    $picker.Filter = 'ZIP archives (*.zip)|*.zip'
    $picker.InitialDirectory = Join-Path $env:USERPROFILE 'Downloads'
    if ($picker.ShowDialog() -ne 'OK') { return }
    $source = $picker.FileName
    if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne '9AECC5D4EB5B558111574539B41FEA561C1395FF6DF0468F4F4C9CDF7E6DE131') { throw 'This is not the verified complete V10.7 ZIP. Select the exact uploaded archive.' }
    $disk = Get-PSDrive -Name ([IO.Path]::GetPathRoot($env:LOCALAPPDATA).Substring(0,1))
    if ($disk.Free -lt 3GB) { throw 'Free at least 3 GB of disk space before building.' }
    $temp = Join-Path $env:LOCALAPPDATA ('ChessArena-build-' + [guid]::NewGuid().ToString('N'))
    $dest = Join-Path $env:LOCALAPPDATA ('ChessArena107-Rebuilt-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $temp | Out-Null
    Write-Host '[1/5] Extracting and verifying original game...'
    $payload = Join-Path $temp 'payload'
    Expand-Archive -LiteralPath $source -DestinationPath $payload
    $manifest = Get-Content (Join-Path $payload 'payload.json') -Raw | ConvertFrom-Json
    foreach ($entry in $manifest.PSObject.Properties) {
        $file = Join-Path $payload $entry.Name
        if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $entry.Value) { throw "Payload verification failed: $($entry.Name)" }
    }
    if (@(Get-ChildItem (Join-Path $payload 'assets\music') -Filter '*.ogg' -File).Count -ne 34) { throw 'Soundtrack files incomplete.' }
    if (@(Get-ChildItem (Join-Path $payload 'assets\portraits') -Filter '*.svg' -File).Count -ne 7) { throw 'Portrait files incomplete.' }
    Write-Host '[2/5] Downloading official Windows Electron runtime...'
    $version = '45.6.1'
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') {'arm64'} else {'x64'}
    $name = "electron-v$version-win32-$arch.zip"
    $base = "https://github.com/electron/electron/releases/download/v$version/"
    $runtime = Join-Path $temp $name
    $sums = Join-Path $temp 'SHASUMS256.txt'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -UseBasicParsing -Uri ($base + 'SHASUMS256.txt') -OutFile $sums
    $line = @(Get-Content $sums | Where-Object { $_ -match ('^[0-9a-fA-F]{64}\s+\*?' + [regex]::Escape($name) + '$') })
    if ($line.Count -ne 1) { throw 'Official runtime checksum unavailable.' }
    Invoke-WebRequest -UseBasicParsing -Uri ($base + $name) -OutFile $runtime
    if ((Get-FileHash -LiteralPath $runtime -Algorithm SHA256).Hash -ne ($line[0] -split '\s+')[0]) { throw 'Runtime checksum mismatch.' }
    Write-Host '[3/5] Creating fresh desktop application...'
    Expand-Archive -LiteralPath $runtime -DestinationPath $dest
    $appDir = Join-Path $dest 'resources\app'
    New-Item -ItemType Directory -Path $appDir | Out-Null
    Copy-Item -LiteralPath (Join-Path $payload 'index.html') -Destination $appDir
    Copy-Item -LiteralPath (Join-Path $payload 'assets') -Destination $appDir -Recurse
    $package = '{"name":"chess-arena-rebuilt","productName":"Chess Arena","version":"10.7.0","main":"main.js","private":true}'
    $main = @'
const {app,BrowserWindow,ipcMain,Menu,dialog}=require('electron');
const fs=require('node:fs'),path=require('node:path');
app.setName('Chess Arena');
app.setPath('userData',path.join(app.getPath('appData'),'ChessArenaRebuilt'));
const root=app.getPath('userData'),save=path.join(root,'progress.json');
fs.mkdirSync(root,{recursive:true});
if(!fs.existsSync(save)){
 for(const name of ['progress.json','progress.json.bak']){
  try{const text=fs.readFileSync(path.join(app.getPath('appData'),'ChessArena',name),'utf8');const p=JSON.parse(text);if(!Array.isArray(p.boards)||!Array.isArray(p.pieces)||!Number.isFinite(p.coins))continue;fs.writeFileSync(save,text,{flag:'wx'});break}catch{}
 }
}
let win;
function trusted(e){if(!win||e.sender!==win.webContents||e.senderFrame!==win.webContents.mainFrame)throw Error('Untrusted sender');}
ipcMain.handle('arena:load',e=>{trusted(e);for(const p of [save,save+'.bak'])try{const t=fs.readFileSync(p,'utf8');JSON.parse(t);return t}catch{}return null});
ipcMain.handle('arena:save',(e,t)=>{trusted(e);if(typeof t!=='string'||t.length>2000000)throw Error('Invalid save');const p=JSON.parse(t);if(!Array.isArray(p.boards)||!Array.isArray(p.pieces)||!Number.isFinite(p.coins))throw Error('Invalid profile');if(fs.existsSync(save))fs.copyFileSync(save,save+'.bak');fs.writeFileSync(save+'.tmp',t);fs.renameSync(save+'.tmp',save);return true});
ipcMain.handle('arena:fullscreen',e=>{trusted(e);win.setFullScreen(!win.isFullScreen())});
app.whenReady().then(async()=>{
 win=new BrowserWindow({title:'Chess Arena V10.7 - Rebuilt',width:1280,height:900,minWidth:720,minHeight:600,show:false,webPreferences:{preload:path.join(__dirname,'preload.js'),contextIsolation:true,nodeIntegration:false,sandbox:true}});
 win.webContents.setWindowOpenHandler(()=>({action:'deny'}));
 win.webContents.on('will-navigate',e=>e.preventDefault());
 win.webContents.on('console-message',(_e,details)=>{if(details&&details.level==='error')fs.appendFileSync(path.join(root,'renderer-errors.log'),String(details.message)+'\n')});
 win.once('ready-to-show',()=>win.show());
 Menu.setApplicationMenu(Menu.buildFromTemplate([{label:'Chess Arena',submenu:[{label:'About this build',click:()=>dialog.showMessageBox(win,{message:'V10.7 Rebuilt',detail:'Complete local audio and portraits. Separate save profile. Automatic updates are not enabled in this build.'})},{role:'togglefullscreen'},{role:'quit'}]},{label:'View',submenu:[{role:'reload'},{role:'toggleDevTools'}]}]));
 await win.loadFile(path.join(__dirname,'index.html'));
}).catch(e=>{dialog.showErrorBox('Chess Arena startup error',String(e));app.quit()});
app.on('window-all-closed',()=>app.quit());
'@
    $preload = @'
const {contextBridge,ipcRenderer}=require('electron');
contextBridge.exposeInMainWorld('arenaDesktop',{load:()=>ipcRenderer.invoke('arena:load'),save:t=>ipcRenderer.invoke('arena:save',t),fullscreen:()=>ipcRenderer.invoke('arena:fullscreen')});
'@
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText((Join-Path $appDir 'package.json'),$package,$utf8)
    [IO.File]::WriteAllText((Join-Path $appDir 'main.js'),$main,$utf8)
    [IO.File]::WriteAllText((Join-Path $appDir 'preload.js'),$preload,$utf8)
    $defaultApp = Join-Path $dest 'resources\default_app.asar'
    if (Test-Path -LiteralPath $defaultApp) { Remove-Item -LiteralPath $defaultApp }
    $exe = Join-Path $dest 'Chess Arena.exe'
    Move-Item -LiteralPath (Join-Path $dest 'electron.exe') -Destination $exe
    Write-Host '[4/5] Creating desktop shortcut...'
    $desktop = [Environment]::GetFolderPath('Desktop')
    $shortcutPath = Join-Path $desktop ('Chess Arena V10.7 Rebuilt ' + (Get-Date -Format 'HHmmss') + '.lnk')
    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $exe
    $shortcut.WorkingDirectory = $dest
    $shortcut.Save()
    Write-Host '[5/5] Build complete.' -ForegroundColor Green
    Write-Host "EXE: $exe"
    Write-Host "Save: $env:APPDATA\ChessArenaRebuilt\progress.json"
    Write-Host 'Keep the entire new application folder together. Old installation untouched.'
    Remove-Item -LiteralPath $temp -Recurse -Force
    Start-Process -FilePath $exe -WorkingDirectory $dest
} catch {
    Write-Host ("BUILD FAILED: " + $_.Exception.Message) -ForegroundColor Red
} finally {
    Read-Host 'Press Enter to close'
}

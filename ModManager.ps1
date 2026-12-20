param([switch]$Remove,[string]$Game,[string]$Data=$env:LOCALAPPDATA)
$ErrorActionPreference='Stop'
function Locate {
    $steam=(Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        $libs=@($steam)
        $vdf=Join-Path $steam 'steamapps/libraryfolders.vdf'
        if(Test-Path -LiteralPath $vdf){
            foreach($line in Get-Content -LiteralPath $vdf -Encoding UTF8){
                if($line -match '"path"\s+"([^"]+)"'){ $libs+=$Matches[1].Replace('\\','\') }
            }
        }
        foreach($lib in $libs){
            $manifest=Join-Path $lib 'steamapps/appmanifest_1374490.acf'
            if(Test-Path -LiteralPath $manifest){
                $acf=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8
                if($acf -match '"installdir"\s+"([^"]+)"'){
                    $root=Join-Path $lib "steamapps/common/$($Matches[1])"
                    if(Test-Path -LiteralPath "$root/RSDragonwilds/Content/Paks"){return $root}
                }
            }
        }
    }
    Add-Type -AssemblyName System.Windows.Forms
    $box=New-Object System.Windows.Forms.FolderBrowserDialog
    $box.Description='请选择 Steam 浏览本地文件打开的游戏根目录'
    if($box.ShowDialog() -ne 'OK'){throw '已取消选择'}
    return $box.SelectedPath
}
function BackupGame {
    $saved=Join-Path $Data 'RSDragonwilds/Saved'
    $backup=Join-Path $state ('Backup-'+[guid]::NewGuid().ToString('N'))
    if(!(Test-Path -LiteralPath "$saved/SaveGames" -PathType Container)){throw '未发现世界存档，请先在 Steam 启动游戏并存档。'}
    [void][IO.Directory]::CreateDirectory($backup)
    foreach($sub in 'SaveGames','SaveCharacters'){
        if(Test-Path -LiteralPath "$saved/$sub"){
            Copy-Item -LiteralPath "$saved/$sub" -Destination "$backup/$sub" -Recurse -Force
        }
    }
    Write-Host "存档备份 $backup"
}
function CheckName([string]$name) {
    if($name -notmatch '^[\p{L}\p{N}_ .+()-]+\.(pak|ucas|utoc)$' -or $name -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])\.') {throw "文件名不支持 $name"}
}
function NoLink($path){
    if((Test-Path -LiteralPath $path) -and ((Get-Item -Force -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "请移除目录链接后重试 $path"}
}
function Main {
    if(Get-Process -Name 'RSDragonwilds*' -ErrorAction SilentlyContinue){throw '请先完全退出游戏'}
    if(!$Remove){
        NoLink "$PSScriptRoot/Mods"
        $items=@(Get-ChildItem -LiteralPath "$PSScriptRoot/Mods" -Force | Where-Object Name -ne '.gitkeep')
        if(!$items.Count){throw '未找到 Mod。请先把解压后的 .pak 和配套 .ucas、.utoc 文件放入 Mods 文件夹。'}
        foreach($f in $items){
            if($f.PSIsContainer){throw '请将模组文件直接放入 Mods，不要放文件夹。'}
            CheckName $f.Name
            NoLink $f.FullName
            if(!$f.Length){throw "文件为空 $f"}
            if($items.Name -notcontains ($f.BaseName+'.pak')){throw "缺少配套 PAK $f"}
            if(($items.Name -contains ($f.BaseName+'.ucas')) -xor ($items.Name -contains ($f.BaseName+'.utoc'))){throw "缺少配套 UCAS 或 UTOC $f"}
        }
    }
    $root=if($Game){$Game}else{Locate}
    $paks=Join-Path $root 'RSDragonwilds/Content/Paks'
    if(!(Test-Path -LiteralPath $paks -PathType Container)){throw '找不到游戏的 Content/Paks，请选择游戏根目录。'}
    $dest=Join-Path $paks '~mods'
    NoLink $dest
    $state=Join-Path $Data 'Dragonwilds-Modpack-CN'
    $log=Join-Path $state 'installed.json'
    Write-Host "目标目录 $dest"
    if($Remove){
        if(!(Test-Path -LiteralPath $log)){throw '没有本工具的安装记录。'}
        $record=Get-Content -LiteralPath $log -Raw -Encoding UTF8 | ConvertFrom-Json
        if($record.path -ne $dest){throw '游戏目录与安装记录不一致。'}
        $keep=@()
        foreach($entry in $record.files){
            CheckName $entry.name
            $path=Join-Path $dest $entry.name
            if(!(Test-Path -LiteralPath $path)){continue}
            NoLink $path
            if((Get-FileHash -LiteralPath $path).Hash -eq $entry.hash){[IO.File]::Delete($path)}
            else{$keep+=$entry.name}
        }
        if($keep.Count){throw "已保留内容变化的文件，请手动核对 $keep"}
        [IO.File]::Delete($log)
        Write-Host '卸载完成，存档和备份已保留。'
        return
    }
    if(Test-Path -LiteralPath $log){throw '已有安装记录，请先卸载旧版。'}
    $list=@(foreach($f in $items){
        $target=Join-Path $dest $f.Name
        if(Test-Path -LiteralPath $target){throw "发现同名文件，已停止 $target"}
        [pscustomobject]@{name=$f.Name;hash=(Get-FileHash -LiteralPath $f.FullName).Hash}
    })
    [void][IO.Directory]::CreateDirectory($state)
    BackupGame
    [void][IO.Directory]::CreateDirectory($dest)
    $json=@{path=$dest;files=$list} | ConvertTo-Json -Depth 5
    $created=@()
    try{
        foreach($entry in $list){
            $target=Join-Path $dest $entry.name
            [IO.File]::Copy((Join-Path "$PSScriptRoot/Mods" $entry.name),$target,$false)
            $created+=$target
            if((Get-FileHash -LiteralPath $target).Hash -ne $entry.hash){throw '校验失败'}
        }
        [IO.File]::WriteAllText($log,$json,[Text.Encoding]::UTF8)
    }catch{
        foreach($path in $created){[IO.File]::Delete($path)}
        throw
    }
    Write-Host "安装完成，共 $($list.Count) 个文件。请从 Steam 启动游戏。"
}
if($MyInvocation.InvocationName -eq "."){return}
try{Main}catch{Write-Host $_.Exception.Message -ForegroundColor Red;exit 1}

param([string]$Root,[string]$Local=$env:LOCALAPPDATA,[switch]$Uninstall,[switch]$Weight,[string]$OfflineZip)
. "$PSScriptRoot/ModManager.ps1" -Game $Root -Data $Local
$state=Join-Path $Local 'Dragonwilds-Modpack-CN'
$hash='3e6e87f5cf10a58aebf0d75d244f28168c0a5ffd128af36008070b758747cec9'
$url='https://github.com/MichaelRyan2319/RSDragonwilds-UE4SS/releases/download/v3.0.1-1217-r2/UE4SS-RSDragonwilds.zip'
function InstallPack {
    if(Get-Process -Name 'RSDragonwilds*' -ErrorAction SilentlyContinue){throw '请先退出游戏'}
    $base=if($Root){$Root}else{Locate}
    $win=Join-Path $base 'RSDragonwilds/Binaries/Win64'
    if(!(Test-Path -LiteralPath "$win/RSDragonwilds-Win64-Shipping.exe" -PathType Leaf)){throw '请选 Steam 浏览本地文件打开的游戏根目录。'}
    $ue="$win/ue4ss"
    $dll="$win/dwmapi.dll"
    $folder="$ue/Mods"
    foreach($dir in $win,$ue,$folder,$dll){NoLink $dir}
    $log="$state/pack.json"
    $names=@('InfiniteLawRunes','DragonWildsAutoPickup')
    Write-Host "游戏目录 $win"
    if($Uninstall){
        if(!(Test-Path -LiteralPath $log)){throw '没有本整合包的安装记录。'}
        $rec=Get-Content -Raw -Encoding UTF8 -LiteralPath $log | ConvertFrom-Json
        if($rec.win -ne $win){throw '安装位置不匹配'}
        $old="$state/Removed-$([guid]::NewGuid().ToString('N'))"
        [void][IO.Directory]::CreateDirectory($old)
        foreach($n in $names+@('InfinityStamina')){
            if($rec.mods -contains $n -and (Test-Path -LiteralPath "$folder/$n")){
                NoLink "$folder/$n"
                Move-Item -LiteralPath "$folder/$n" -Destination $old
            }
        }
        if($rec.loader -and (Test-Path -LiteralPath $dll)){
            if((Get-FileHash -LiteralPath $dll).Hash -eq $rec.dllHash){
                Move-Item -LiteralPath $dll -Destination $old
                Write-Host '已停用本包安装的加载器，保留 ue4ss 目录。后来加装的其他 Lua 模组也会暂停加载。'
            }else{Write-Host '加载器已被更换，原样保留。'}
        }
        [IO.File]::Delete($log)
        Write-Host "模组已移出，保存在 $old"
        return
    }
    if(Test-Path -LiteralPath $log){throw '已安装，请先双击卸载。'}
    $need=!(Test-Path -LiteralPath $dll)
    if($Weight){
        if($need -or !(Test-Path -LiteralPath "$ue/UE4SS.dll") -or ([Diagnostics.FileVersionInfo]::GetVersionInfo("$ue/UE4SS.dll").FileMajorPart -lt 4)){throw '负重版要求已有可识别的 UE4SS 4.x。请改用默认版或按说明手动安装可选项。'}
        $names+='InfinityStamina'
    }
    if(!$need -and !(Test-Path -LiteralPath "$ue/UE4SS.dll")){throw '已有其他 dwmapi.dll，停止以免冲突。'}
    if($need -and (Test-Path -LiteralPath $ue)){
        $previous="$state/loader.json"
        if(!(Test-Path -LiteralPath $previous)){throw '存在未知 ue4ss 目录，未覆盖。'}
        $prev=Get-Content -Raw -Encoding UTF8 -LiteralPath $previous | ConvertFrom-Json
        if($prev.win -ne $win -or (Get-FileHash -LiteralPath "$ue/UE4SS.dll").Hash -ne $prev.core){throw '现有 UE4SS 不匹配，请先检查。'}
    }
    foreach($n in $names){
        if(Test-Path -LiteralPath "$folder/$n"){throw "已有同名模组 $n，取消安装。"}
    }
    BackupGame
    $tmp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($tmp)
    $made=@()
    try{
        if($need){
            $archive=$OfflineZip
            if(!$archive){$archive="$PSScriptRoot/UE4SS-RSDragonwilds.zip"}
            if(!(Test-Path -LiteralPath $archive)){
                Write-Host '正在从 GitHub 下载 UE4SS 加载器（约 9 MB）'
                [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
                $archive="$tmp/loader.zip"
                Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $archive -TimeoutSec 120
            }
            if((Get-FileHash -LiteralPath $archive).Hash -ne $hash){throw '加载器 SHA256 不匹配，拒绝安装。'}
            Expand-Archive -LiteralPath $archive -DestinationPath "$tmp/stage"
            $src="$tmp/stage/Binaries/Win64"
            if(!(Test-Path -LiteralPath $ue)){
                [void][IO.Directory]::CreateDirectory($ue)
                $made+=$ue
                Copy-Item -Path "$src/ue4ss/*" -Destination $ue -Force -Recurse
            }
            $core=(Get-FileHash -LiteralPath "$src/ue4ss/UE4SS.dll").Hash
            if((Get-FileHash -LiteralPath "$ue/UE4SS.dll").Hash -ne $core){throw '加载器校验失败'}
            @{win=$win;core=$core}|ConvertTo-Json|Set-Content -LiteralPath "$state/loader.json" -Encoding UTF8
        }
        if(!(Test-Path -LiteralPath $folder)){throw 'UE4SS 缺少 Mods 目录。'}
        foreach($n in $names){
            $source=if($n -eq 'InfinityStamina'){"$PSScriptRoot/Optional/$n"}else{"$PSScriptRoot/Pack/$n"}
            $to="$folder/$n"
            [void][IO.Directory]::CreateDirectory($to)
            $made+=$to
            foreach($file in Get-ChildItem -LiteralPath $source -File -Recurse -Force){
                $rel=$file.FullName.Substring($source.Length+1)
                if($rel -notmatch '^(Scripts[\\/][a-z_]+\.lua|enabled\.txt|config\.txt)$'){throw "未识别文件 $rel"}
                $out=Join-Path $to $rel
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
                [IO.File]::Copy($file.FullName,$out,$false)
                if((Get-FileHash -LiteralPath $out).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash){throw '模组校验失败'}
            }
            foreach($required in 'Scripts/main.lua','enabled.txt'){
                if(!(Test-Path -LiteralPath "$to/$required")){throw "缺少 $required"}
            }
        }
        if($need){
            [IO.File]::Copy("$src/dwmapi.dll",$dll,$false)
            $made+=$dll
        }
        @{win=$win;mods=$names;loader=$need;dllHash=(Get-FileHash -LiteralPath $dll).Hash}|ConvertTo-Json|Set-Content -LiteralPath $log -Encoding UTF8
        Write-Host '安装完成。请从 Steam 进入单人世界。F9 拾取，Ctrl+F6 切换法律符文补给。'
    }catch{
        [array]::Reverse($made)
        foreach($path in $made){Remove-Item -LiteralPath $path -Recurse -Force}
        throw
    }finally{Remove-Item -LiteralPath $tmp -Recurse -Force}
}
try{InstallPack}catch{Write-Host $_.Exception.Message -ForegroundColor Red;exit 1}

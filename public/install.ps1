# Interactive installer for GUI.for.Clash and GUI.for.SingBox.
# irm https://gui-for-cores.github.io/install.ps1 | iex

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$script:UA = 'GUI.for.Cores-install'
$script:ConIn = $null
$script:ARCH = $null
$script:OS_NAME = $null
$script:REPO = $null
$script:APP_ID = $null
$script:BIN_NAME = $null
$script:LINK_NAME = $null
$script:SCHEME = $null
$script:APP_TITLE = $null
$script:COMMENT_EN = $null
$script:COMMENT_ZH = $null
$script:MIRROR = ''
$script:TMP = $null

function Cleanup {
    if ($script:TMP -and (Test-Path -LiteralPath $script:TMP)) {
        Remove-Item -LiteralPath $script:TMP -Recurse -Force -ErrorAction SilentlyContinue
        $script:TMP = $null
    }
}

function die {
    param([string]$Message)
    Cleanup
    $host.UI.WriteErrorLine("错误：$Message")
    throw 'GUI.for.Cores-install:stop'
}

function info {
    param([string]$Message)
    Write-Host $Message
}

function Init-ConsoleInput {
    try {
        $fs = New-Object System.IO.FileStream(
            '\\.\CONIN$',
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::ReadWrite
        )
        $script:ConIn = New-Object System.IO.StreamReader($fs, [Console]::InputEncoding, $false)
        return $true
    } catch {
        return $false
    }
}

function Read-ConsoleLine {
    if ($null -eq $script:ConIn) {
        die "需要交互式终端。请在 PowerShell 中运行，或使用：irm https://gui-for-cores.github.io/install.ps1 | iex"
    }
    $line = $script:ConIn.ReadLine()
    if ($null -eq $line) {
        die "读取输入失败。"
    }
    return $line
}

function ask {
    param([string]$Prompt, [string]$Default = '')
    if ($Default) {
        Write-Host -NoNewline "$Prompt [$Default]: "
    } else {
        Write-Host -NoNewline "${Prompt}: "
    }
    $ans = Read-ConsoleLine
    if ($ans -eq '') { return $Default }
    return $ans
}

function yesno {
    param([string]$Prompt, [string]$Default = 'n')
    if ($Default -eq 'y') { $hint = 'Y/n' } else { $hint = 'y/N' }
    while ($true) {
        Write-Host -NoNewline "$Prompt [$hint]: "
        $ans = (Read-ConsoleLine).Trim()
        if ($ans -eq '') { $ans = $Default }
        switch -Regex ($ans) {
            '^(y|Y|yes|YES)$' { return $true }
            '^(n|N|no|NO)$' { return $false }
            default { Write-Host '请输入 y 或 n' }
        }
    }
}

function choose {
    param([string]$Prompt)
    Write-Host -NoNewline "${Prompt}: "
    return Read-ConsoleLine
}

function Expand-UserPath {
    param([string]$Path)
    $p = $Path.Trim().Trim('"').Trim("'")
    $p = [Environment]::ExpandEnvironmentVariables($p)
    if ($p -eq '~') {
        $p = $env:USERPROFILE
    } elseif ($p -like '~\*' -or $p -like '~/*') {
        $p = Join-Path $env:USERPROFILE $p.Substring(2)
    }
    if (-not [System.IO.Path]::IsPathRooted($p)) {
        $p = Join-Path (Get-Location).Path $p
    }
    return [System.IO.Path]::GetFullPath($p)
}

function PathsEqual {
    param([string]$A, [string]$B)
    $na = [System.IO.Path]::GetFullPath($A).TrimEnd('\', '/')
    $nb = [System.IO.Path]::GetFullPath($B).TrimEnd('\', '/')
    return [string]::Equals($na, $nb, [System.StringComparison]::OrdinalIgnoreCase)
}

function detect_arch {
    $osArch = $env:PROCESSOR_ARCHITEW6432
    if ([string]::IsNullOrEmpty($osArch)) {
        $osArch = $env:PROCESSOR_ARCHITECTURE
    }
    switch ($osArch.ToUpperInvariant()) {
        'AMD64' { $script:ARCH = 'amd64' }
        'ARM64' { $script:ARCH = 'arm64' }
        'X86' { $script:ARCH = '386' }
        default { die "不支持的架构：$osArch。仅支持 amd64、arm64 与 386。" }
    }
}

function detect_os {
    $name = $null
    try {
        $name = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).ProductName
    } catch {
        $name = $null
    }
    if ([string]::IsNullOrEmpty($name)) {
        $name = 'Windows'
    }
    $script:OS_NAME = $name
}

function select_app {
    info ''
    info '请选择要安装的程序：'
    info '  1) GFC  — GUI.for.Clash'
    info '  2) GFS  — GUI.for.SingBox'
    while ($true) {
        $c = (choose '请输入序号').Trim()
        switch -Regex ($c) {
            '^(1|gfc|GFC|Gfc)$' {
                $script:REPO = 'GUI-for-Cores/GUI.for.Clash'
                $script:APP_ID = 'GUI.for.Clash'
                $script:BIN_NAME = 'GUI.for.Clash.exe'
                $script:LINK_NAME = 'gui-for-clash'
                $script:SCHEME = 'clash'
                $script:APP_TITLE = 'GUI.for.Clash'
                $script:COMMENT_EN = 'A GUI client for Clash'
                $script:COMMENT_ZH = '适用于 Clash 的图形客户端'
                return
            }
            '^(2|gfs|GFS|Gfs)$' {
                $script:REPO = 'GUI-for-Cores/GUI.for.SingBox'
                $script:APP_ID = 'GUI.for.SingBox'
                $script:BIN_NAME = 'GUI.for.SingBox.exe'
                $script:LINK_NAME = 'gui-for-singbox'
                $script:SCHEME = 'sing-box'
                $script:APP_TITLE = 'GUI.for.SingBox'
                $script:COMMENT_EN = 'A GUI client for sing-box'
                $script:COMMENT_ZH = '适用于 sing-box 的图形客户端'
                return
            }
            default { Write-Host '请输入 1 或 2' }
        }
    }
}

function default_dir {
    return [System.IO.Path]::Combine($env:LOCALAPPDATA, 'Programs', $script:APP_ID)
}

function data_dir {
    return Join-Path $env:LOCALAPPDATA $script:APP_ID
}

function desktop_shortcut_path {
    return Join-Path ([Environment]::GetFolderPath('Desktop')) "$($script:APP_TITLE).lnk"
}

function startmenu_shortcut_path {
    $programs = Join-Path ([Environment]::GetFolderPath('StartMenu')) 'Programs'
    return Join-Path $programs "$($script:APP_TITLE).lnk"
}

function link_cmd_dir {
    return [System.IO.Path]::Combine($env:LOCALAPPDATA, 'Programs', 'bin')
}

function link_cmd_path {
    return Join-Path (link_cmd_dir) "$($script:LINK_NAME).cmd"
}

function protocol_key_path {
    return "HKCU:\Software\Classes\$($script:SCHEME)"
}

function Get-ShortcutTarget {
    param([string]$LnkPath)
    if (-not (Test-Path -LiteralPath $LnkPath)) { return $null }
    try {
        $sh = New-Object -ComObject WScript.Shell
        try {
            $sc = $sh.CreateShortcut($LnkPath)
            $target = $sc.TargetPath
        } finally {
            [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($sh)
        }
        if ($target -and (Test-Path -LiteralPath $target)) {
            return $target
        }
    } catch {
        return $null
    }
    return $null
}

function Get-CmdShimTarget {
    param([string]$CmdPath)
    if (-not (Test-Path -LiteralPath $CmdPath)) { return $null }
    foreach ($line in Get-Content -LiteralPath $CmdPath -ErrorAction SilentlyContinue) {
        if ($line -match '^\s*set\s+"APP=(.*)"\s*$') {
            $target = $Matches[1]
            if ($target -and (Test-Path -LiteralPath $target)) {
                return $target
            }
        }
    }
    return $null
}

function Get-ProtocolTarget {
    $cmdKey = "$(protocol_key_path)\shell\open\command"
    if (-not (Test-Path -LiteralPath $cmdKey)) { return $null }
    try {
        $cmd = (Get-ItemProperty -LiteralPath $cmdKey -ErrorAction Stop).'(default)'
    } catch {
        return $null
    }
    if ([string]::IsNullOrEmpty($cmd)) { return $null }
    if ($cmd -match '^"([^"]+)"') {
        $target = $Matches[1]
        if (Test-Path -LiteralPath $target) { return $target }
    }
    return $null
}

function find_existing {
    $d = default_dir
    $exe = Join-Path $d $script:BIN_NAME
    if (Test-Path -LiteralPath $exe) { return $d }

    $target = Get-CmdShimTarget (link_cmd_path)
    if ($target) { return [System.IO.Path]::GetDirectoryName($target) }

    foreach ($lnk in @((startmenu_shortcut_path), (desktop_shortcut_path))) {
        $target = Get-ShortcutTarget $lnk
        if ($target) { return [System.IO.Path]::GetDirectoryName($target) }
    }

    $target = Get-ProtocolTarget
    if ($target) { return [System.IO.Path]::GetDirectoryName($target) }

    return $null
}

function is_system_path {
    param([string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    $candidates = @()
    foreach ($root in @(
        ${env:ProgramFiles},
        ${env:ProgramFiles(x86)},
        $env:WINDIR,
        $env:ProgramData,
        (Join-Path $env:SystemDrive 'Windows'),
        (Join-Path $env:SystemDrive 'Program Files'),
        (Join-Path $env:SystemDrive 'Program Files (x86)')
    )) {
        if ([string]::IsNullOrEmpty($root)) { continue }
        $candidates += [System.IO.Path]::GetFullPath($root).TrimEnd('\')
    }
    foreach ($root in $candidates) {
        if ([string]::Equals($full.TrimEnd('\'), $root, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
        if ($full.StartsWith($root + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Test-PathHasSpacesOrCjk {
    param([string]$Path)
    if ($Path -match '\s') { return $true }
    foreach ($ch in $Path.ToCharArray()) {
        $code = [int]$ch
        if (($code -ge 0x2E80 -and $code -le 0x9FFF) -or
            ($code -ge 0xF900 -and $code -le 0xFAFF) -or
            ($code -ge 0xFF00 -and $code -le 0xFFEF) -or
            ($code -ge 0x3000 -and $code -le 0x303F) -or
            ($code -ge 0x20000 -and $code -le 0x2FA1F)) {
            return $true
        }
    }
    return $false
}

function Test-ParentWritable {
    param([string]$Path)
    $parent = $Path
    while ($parent -and -not (Test-Path -LiteralPath $parent)) {
        $next = [System.IO.Path]::GetDirectoryName($parent)
        if ([string]::IsNullOrEmpty($next) -or $next -eq $parent) { break }
        $parent = $next
    }
    if (-not $parent -or -not (Test-Path -LiteralPath $parent)) {
        return $false
    }
    $testFile = Join-Path $parent ([guid]::NewGuid().ToString() + '.tmp')
    try {
        $s = [System.IO.File]::Open($testFile, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $s.Close()
        Remove-Item -LiteralPath $testFile -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Remove-Item -LiteralPath $testFile -Force -ErrorAction SilentlyContinue
        return $false
    }
}

function api_get {
    param([string]$Url)
    $headers = @{
        Accept              = 'application/vnd.github+json'
        'User-Agent'        = $script:UA
        'X-GitHub-Api-Version' = '2022-11-28'
    }
    $token = $env:GH_TOKEN
    if ([string]::IsNullOrEmpty($token)) { $token = $env:GITHUB_TOKEN }
    if (-not [string]::IsNullOrEmpty($token)) {
        $headers['Authorization'] = "Bearer $token"
    }
    return Invoke-RestMethod -Uri $Url -Headers $headers -UseBasicParsing
}

function api_path {
    param([string]$Url)
    if ($Url.StartsWith('https://api.github.com/')) {
        return $Url.Substring('https://api.github.com/'.Length)
    }
    return $Url
}

function parse_asset {
    param($Release, [string]$Want)
    $tag = [string]$Release.tag_name
    $assets = @($Release.assets)
    foreach ($a in $assets) {
        if ($a.name -eq $Want) {
            $digest = ''
            if ($a.PSObject.Properties['digest'] -and $a.digest) {
                $digest = [string]$a.digest
            }
            return @{
                Tag    = $tag
                Url    = [string]$a.browser_download_url
                Digest = $digest
            }
        }
    }
    return $null
}

function fetch_release {
    param([string]$Tag)
    $want = "$($script:APP_ID)-windows-$($script:ARCH).zip"
    if ([string]::IsNullOrEmpty($Tag) -or $Tag -eq 'latest') {
        $url = "https://api.github.com/repos/$($script:REPO)/releases/latest"
    } else {
        if ($Tag -notlike 'v*') { $Tag = "v$Tag" }
        $url = "https://api.github.com/repos/$($script:REPO)/releases/tags/$Tag"
    }

    # API is always direct so the digest cannot be spoofed by a download mirror.
    $release = $null
    try {
        $release = api_get $url
    } catch {
        $release = $null
    }
    if ($null -eq $release) {
        $gh = Get-Command gh -ErrorAction SilentlyContinue
        if ($gh) {
            try {
                $raw = & gh api (api_path $url) 2>$null
                if ($LASTEXITCODE -eq 0 -and $raw) {
                    $release = $raw | ConvertFrom-Json
                }
            } catch {
                $release = $null
            }
        }
    }
    if ($null -eq $release) {
        die @"
无法获取版本信息：$url
若遇到 GitHub API 限流，可设置 GH_TOKEN 后重试。
"@
    }

    $out = parse_asset $release $want
    if ($null -eq $out) {
        die "该版本没有资源：$want"
    }
    return $out
}

function normalize_mirror {
    param([string]$Prefix)
    $p = $Prefix.Trim()
    if ($p -eq '') { return $p }
    if ($p.EndsWith('/') -or $p.Contains('?') -or $p.Contains('=')) {
        return $p
    }
    return "$p/"
}

function mirror_url {
    param([string]$Url)
    if ([string]::IsNullOrEmpty($script:MIRROR)) { return $Url }
    return "$($script:MIRROR)$Url"
}

function ask_mirror {
    $script:MIRROR = ''
    info ''
    if (yesno '是否使用 GitHub 加速镜像？' 'n') {
        info '请输入镜像前缀，将加在原 GitHub 下载地址前面。'
        info '例如：https://ghfast.top/'
        info '（API 仍直连 GitHub，用于获取 SHA256。）'
        $script:MIRROR = normalize_mirror (ask '镜像前缀')
        if ([string]::IsNullOrEmpty($script:MIRROR)) {
            die '未输入镜像前缀'
        }
    }
}

function Invoke-FileDownload {
    param([string]$Url, [string]$OutFile)
    $max = 3
    $n = 0
    while ($true) {
        $n++
        try {
            Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -UserAgent $script:UA -TimeoutSec 300
            return
        } catch {
            if ($n -ge $max) {
                die "下载失败：$Url"
            }
            info "下载失败，正在重试 ($n/$max)…"
            Start-Sleep -Seconds 2
        }
    }
}

function Expand-ZipTo {
    param([string]$ZipPath, [string]$DestDir)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $destFull = [System.IO.Path]::GetFullPath($DestDir)
    if (-not $destFull.EndsWith([IO.Path]::DirectorySeparatorChar.ToString())) {
        $destFull += [IO.Path]::DirectorySeparatorChar
    }
    New-Item -ItemType Directory -Force -Path $destFull | Out-Null
    $archive = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        foreach ($entry in $archive.Entries) {
            $name = $entry.FullName
            if ([string]::IsNullOrEmpty($name)) { continue }
            $target = [System.IO.Path]::GetFullPath((Join-Path $destFull $name))
            if (-not $target.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                die "压缩包包含非法路径：$name"
            }
            if ($name.EndsWith('/') -or $name.EndsWith('\')) {
                if (-not (Test-Path -LiteralPath $target)) {
                    New-Item -ItemType Directory -Force -Path $target | Out-Null
                }
                continue
            }
            $parent = [System.IO.Path]::GetDirectoryName($target)
            if ($parent -and -not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Force -Path $parent | Out-Null
            }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
        }
    } finally {
        $archive.Dispose()
    }
}

function has_webview2 {
    $guid = '{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
    $keys = @(
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\$guid",
        "HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\$guid",
        "HKCU:\SOFTWARE\Microsoft\EdgeUpdate\Clients\$guid"
    )
    foreach ($k in $keys) {
        if (-not (Test-Path -LiteralPath $k)) { continue }
        try {
            $pv = (Get-ItemProperty -LiteralPath $k -ErrorAction Stop).pv
        } catch {
            continue
        }
        if ($pv -and $pv -ne '0.0.0.0') { return $true }
    }
    return $false
}

function check_deps {
    if (has_webview2) {
        info '  WebView2 运行时：已安装'
        return $true
    }
    info '  WebView2 运行时：未找到'
    return $false
}

function Install-WebView2 {
    $setup = Join-Path $script:TMP 'MicrosoftEdgeWebview2Setup.exe'
    info '正在下载 WebView2 运行时安装程序…'
    Invoke-FileDownload 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' $setup
    info '正在安装 WebView2（可能弹出 UAC）…'
    $p = Start-Process -FilePath $setup -ArgumentList '/silent', '/install' -Wait -PassThru
    if ($p.ExitCode -ne 0 -or -not (has_webview2)) {
        info '警告：WebView2 安装失败或未检测到，程序可能无法启动。'
        info '可稍后从 https://developer.microsoft.com/microsoft-edge/webview2/ 手动安装。'
    } else {
        info 'WebView2 运行时已安装。'
    }
}

function Write-Shortcut {
    param([string]$LnkPath, [string]$Exe, [string]$WorkDir)
    $folder = Split-Path -Parent $LnkPath
    if (-not (Test-Path -LiteralPath $folder)) {
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
    }
    $sh = New-Object -ComObject WScript.Shell
    try {
        $sc = $sh.CreateShortcut($LnkPath)
        $sc.TargetPath = $Exe
        $sc.WorkingDirectory = $WorkDir
        $sc.WindowStyle = 1
        $sc.Description = $script:COMMENT_ZH
        $sc.IconLocation = "$Exe,0"
        $sc.Save()
    } finally {
        [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($sh)
    }
}

function Register-AppProtocol {
    param([string]$Exe)
    $base = protocol_key_path
    New-Item -Path $base -Force | Out-Null
    Set-ItemProperty -Path $base -Name '(default)' -Value "URL:$($script:APP_TITLE) Protocol"
    New-ItemProperty -Path $base -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null
    $icon = Join-Path $base 'DefaultIcon'
    New-Item -Path $icon -Force | Out-Null
    Set-ItemProperty -Path $icon -Name '(default)' -Value "`"$Exe`",0"
    $cmd = Join-Path $base 'shell\open\command'
    New-Item -Path $cmd -Force | Out-Null
    Set-ItemProperty -Path $cmd -Name '(default)' -Value "`"$Exe`" `"%1`""
}

function Unregister-AppProtocol {
    $base = protocol_key_path
    if (-not (Test-Path -LiteralPath $base)) { return }
    $cmdKey = Join-Path $base 'shell\open\command'
    $cmd = $null
    if (Test-Path -LiteralPath $cmdKey) {
        try {
            $cmd = (Get-ItemProperty -LiteralPath $cmdKey -ErrorAction Stop).'(default)'
        } catch {
            $cmd = $null
        }
    }
    if ($cmd -and ($cmd -like "*$($script:BIN_NAME)*")) {
        Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Write-CmdShim {
    param([string]$Exe)
    $dir = link_cmd_dir
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $lines = @(
        '@echo off'
        'setlocal'
        "set `"APP=$Exe`""
        'if not exist "%APP%" ('
        '  echo Program not found: %APP% 1>&2'
        '  exit /b 1'
        ')'
        '"%APP%" %*'
    )
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllLines((link_cmd_path), $lines, $utf8NoBom)
}

function Get-UserPathParts {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($null -eq $userPath) { $userPath = '' }
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($p in $userPath.Split(@(';'), [System.StringSplitOptions]::RemoveEmptyEntries)) {
        $t = $p.Trim()
        if ($t) { [void]$list.Add($t) }
    }
    return $list
}

function PathListContains {
    param([string[]]$Parts, [string]$Dir)
    $norm = $Dir.TrimEnd('\')
    foreach ($p in $Parts) {
        if ([string]::Equals($p.TrimEnd('\'), $norm, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Broadcast-Environment {
    try {
        if (-not ('Win32.InstallNative' -as [type])) {
            Add-Type -Namespace Win32 -Name InstallNative -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(
    IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam,
    uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
        }
        $result = [UIntPtr]::Zero
        $HWND_BROADCAST = [IntPtr]0xffff
        $WM_SETTINGCHANGE = 0x1A
        $SMTO_ABORTIFHUNG = 0x0002
        [void][Win32.InstallNative]::SendMessageTimeout($HWND_BROADCAST, $WM_SETTINGCHANGE, [UIntPtr]::Zero, 'Environment', $SMTO_ABORTIFHUNG, 5000, [ref]$result)
    } catch {
        # 注册表已写入；通知失败不影响安装。
    }
}

function Add-UserPathDir {
    param([string]$Dir)
    $parts = Get-UserPathParts
    if (PathListContains $parts $Dir) {
        if (-not (PathListContains @($env:Path -split ';') $Dir)) {
            $env:Path = "$env:Path;$Dir"
        }
        return
    }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($null -eq $userPath) { $userPath = '' }
    $newPath = if ($userPath.Trim() -eq '') { $Dir } else { "$userPath;$Dir" }
    if ($newPath.Length -gt 2048) {
        info "提示：用户 PATH 过长，未自动添加 $Dir。可将该目录手动加入用户 PATH，或直接运行 $Dir\$($script:LINK_NAME).cmd。"
        return
    }
    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    if (-not (PathListContains @($env:Path -split ';') $Dir)) {
        $env:Path = "$env:Path;$Dir"
    }
    Broadcast-Environment
}

function Remove-UserPathDirIfEmpty {
    param([string]$Dir)
    if (Test-Path -LiteralPath $Dir) {
        $left = Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue
        if ($left) { return }
        Remove-Item -LiteralPath $Dir -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $Dir) { return }
    $parts = Get-UserPathParts
    if (-not (PathListContains $parts $Dir)) { return }
    $kept = @($parts | Where-Object { -not [string]::Equals($_.TrimEnd('\'), $Dir.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase) })
    $newPath = $kept -join ';'
    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    Broadcast-Environment
}

function write_shortcuts_and_protocol {
    param([string]$Dir)
    $exe = Join-Path $Dir $script:BIN_NAME
    Write-Shortcut (desktop_shortcut_path) $exe $Dir
    Write-Shortcut (startmenu_shortcut_path) $exe $Dir
    Register-AppProtocol $exe
}

function do_install {
    $existing = find_existing
    if ($existing) {
        info ''
        info "检测到已安装：$existing"
        info '继续将进行重装 / 修复（程序升级请使用应用内自更新）。'
    }

    if ([string]::IsNullOrEmpty($env:LOCALAPPDATA)) {
        die '未设置 LOCALAPPDATA。'
    }

    info ''
    info '正在获取最新版本…'
    $rel = fetch_release 'latest'
    $tag = $rel.Tag
    $url = $rel.Url
    $digest = $rel.Digest

    $tagIn = (ask '要安装的版本（回车使用最新版）' $tag).Trim()
    if ($tagIn -ne $tag) {
        $rel = fetch_release $tagIn
        $tag = $rel.Tag
        $url = $rel.Url
        $digest = $rel.Digest
    }
    if ([string]::IsNullOrEmpty($url)) { die '未找到下载地址' }
    if ([string]::IsNullOrEmpty($digest)) { die '该资源没有公布 SHA256（GitHub API digest 为空），已中止' }

    $defDir = $existing
    if (-not $defDir) { $defDir = default_dir }
    $dir = Expand-UserPath (ask '安装目录' $defDir)

    if (PathsEqual $dir (data_dir)) {
        info "警告：$dir 与数据目录相同，程序文件将与数据混放，卸载时只会删除程序文件。"
        if (-not (yesno '仍要使用该目录？' 'n')) { return }
    }
    if (Test-PathHasSpacesOrCjk $dir) {
        info '警告：路径中包含空格或中文，可能导致程序运行异常。建议更换目录。'
        if (-not (yesno '仍要使用该目录？' 'n')) { return }
    }
    if (is_system_path $dir) {
        info "警告：$dir 通常需要管理员权限，程序自更新将无法替换二进制文件。"
        if (-not (yesno '仍要使用该目录？' 'n')) { return }
    }
    if (-not (Test-ParentWritable $dir)) {
        die "目录不可写：$dir（自更新需要写入程序所在目录）"
    }

    info ''
    info '检查运行依赖…'
    $doDeps = $false
    if (-not (check_deps)) {
        info '缺少 WebView2 运行时，程序可能无法启动。'
        info '将下载并运行 Microsoft Edge WebView2 官方安装程序（可能弹出 UAC）。'
        if (yesno '现在安装 WebView2 运行时？' 'n') {
            $doDeps = $true
        } else {
            info '已跳过依赖安装，程序可能无法启动。'
        }
    }

    $doShortcuts = $false
    $doLink = $false
    if (yesno "创建桌面与开始菜单快捷方式并注册 $($script:SCHEME):// 协议？" 'y') {
        $doShortcuts = $true
    }
    if (yesno "添加命令行入口 $($script:LINK_NAME) 到用户 PATH？" 'y') {
        $doLink = $true
    }

    ask_mirror
    $url = mirror_url $url

    info ''
    info '即将执行：'
    info "  程序：    $($script:APP_TITLE) ($tag, windows-$($script:ARCH))"
    info "  安装到：  $dir"
    info "  下载：    $url"
    info "  校验：    $digest"
    if ($script:MIRROR) {
        info "  镜像：    $($script:MIRROR)"
    }
    info '  将创建：'
    info "    $dir\$($script:BIN_NAME)"
    if ($doShortcuts) {
        info "    $(desktop_shortcut_path)"
        info "    $(startmenu_shortcut_path)"
        info "    HKCU:\Software\Classes\$($script:SCHEME)"
    }
    if ($doLink) {
        info "    $(link_cmd_path) -> $dir\$($script:BIN_NAME)"
    }
    if ($doDeps) {
        info '  需要管理员权限：安装 WebView2 时可能弹出 UAC'
    } else {
        info '  需要管理员权限：无'
    }
    info "  数据目录 $(data_dir) 不会被改动。"
    if (-not (yesno '确认开始？' 'y')) {
        info '已取消。'
        return
    }

    $script:TMP = Join-Path ([System.IO.Path]::GetTempPath()) ("gfc-install-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $script:TMP | Out-Null

    if ($doDeps) {
        Install-WebView2
    }

    $zip = Join-Path $script:TMP "$($script:APP_ID)-windows-$($script:ARCH).zip"
    info '正在下载…'
    Invoke-FileDownload $url $zip

    $shaWant = $digest
    if ($shaWant -like 'sha256:*') {
        $shaWant = $shaWant.Substring(7)
    } elseif ($shaWant -match '^[A-Za-z0-9]+:') {
        die "无法解析 SHA256：$digest"
    }
    $shaWant = $shaWant.Trim().ToLowerInvariant()
    if ([string]::IsNullOrEmpty($shaWant)) { die "无法解析 SHA256：$digest" }
    $shaGot = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($shaGot -ne $shaWant) {
        die @"
SHA256 校验失败，已中止。
  期望：$shaWant
  实际：$shaGot
"@
    }
    info 'SHA256 校验通过。'

    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Expand-ZipTo $zip $dir
    $exe = Join-Path $dir $script:BIN_NAME
    if (-not (Test-Path -LiteralPath $exe)) {
        die "压缩包中未找到 $($script:BIN_NAME)"
    }

    if ($doShortcuts) {
        write_shortcuts_and_protocol $dir
    }
    if ($doLink) {
        Write-CmdShim $exe
        Add-UserPathDir (link_cmd_dir)
        $sessionParts = @($env:Path -split ';')
        if (-not (PathListContains $sessionParts (link_cmd_dir))) {
            info "提示：当前终端可能无法直接运行 $($script:LINK_NAME)，请新开一个终端后再试。"
        }
    }

    Cleanup
    info ''
    info "安装完成：$exe"
    if (yesno "现在启动 $($script:APP_TITLE)？" 'n') {
        Start-Process -FilePath $exe -WorkingDirectory $dir
        info '已启动。'
    }
}

function do_refresh_desktop {
    $dir = find_existing
    if (-not $dir) {
        $dir = Expand-UserPath (ask '程序所在目录' (default_dir))
    }
    $exe = Join-Path $dir $script:BIN_NAME
    if (-not (Test-Path -LiteralPath $exe)) {
        die "未找到程序：$exe"
    }

    info ''
    info '即将写入：'
    info "  $(desktop_shortcut_path)"
    info "  $(startmenu_shortcut_path)"
    info "  HKCU:\Software\Classes\$($script:SCHEME)"
    info "  目标：$exe"
    if (-not (yesno '确认？' 'y')) {
        info '已取消。'
        return
    }
    write_shortcuts_and_protocol $dir
    info '快捷方式与协议关联已更新。'
}

function do_uninstall {
    $dir = find_existing
    if (-not $dir) {
        $dir = Expand-UserPath (ask '程序所在目录' (default_dir))
    }

    $exe = Join-Path $dir $script:BIN_NAME
    $desktopLnk = desktop_shortcut_path
    $startLnk = startmenu_shortcut_path
    $cmdPath = link_cmd_path
    $proto = protocol_key_path

    info ''
    info '即将删除：'
    if ((Test-Path -LiteralPath $exe) -or (Test-Path -LiteralPath $dir)) {
        info "  程序目录：$dir"
    } else {
        info "  未找到程序目录（$dir）"
    }
    if (Test-Path -LiteralPath $desktopLnk) { info "  $desktopLnk" }
    if (Test-Path -LiteralPath $startLnk) { info "  $startLnk" }
    if (Test-Path -LiteralPath $cmdPath) { info "  $cmdPath" }
    if (Test-Path -LiteralPath $proto) { info "  $proto" }
    if (-not (yesno '确认卸载程序文件？（不会默认删除数据目录）' 'y')) {
        info '已取消。'
        return
    }

    $data = data_dir
    if (Test-Path -LiteralPath $dir) {
        if (PathsEqual $dir $data) {
            info '安装目录与数据目录相同，只删除程序文件，保留数据。'
            Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue
            $icon = Join-Path $dir 'appicon.png'
            if (Test-Path -LiteralPath $icon) {
                Remove-Item -LiteralPath $icon -Force -ErrorAction SilentlyContinue
            }
        } else {
            Remove-Item -LiteralPath $dir -Recurse -Force
        }
    }
    if (Test-Path -LiteralPath $desktopLnk) { Remove-Item -LiteralPath $desktopLnk -Force }
    if (Test-Path -LiteralPath $startLnk) { Remove-Item -LiteralPath $startLnk -Force }
    if (Test-Path -LiteralPath $cmdPath) {
        Remove-Item -LiteralPath $cmdPath -Force
        Remove-UserPathDirIfEmpty (link_cmd_dir)
    }
    Unregister-AppProtocol

    if (Test-Path -LiteralPath $data) {
        info "数据目录：$data"
        if (yesno '是否同时删除数据目录？（默认保留）' 'n') {
            Remove-Item -LiteralPath $data -Recurse -Force
            info '已删除数据目录。'
        } else {
            info '已保留数据目录。'
        }
    }

    info '卸载完成。'
}

function main_menu {
    $existing = find_existing
    info ''
    info "已选择：$($script:APP_TITLE)"
    if ($existing) {
        info "已安装：$existing"
    }
    info '  1) 安装'
    info '  2) 更新桌面入口'
    info '  3) 卸载'
    info '  4) 退出'
    info '（程序升级请使用应用内自更新。）'
    while ($true) {
        $c = (choose '请输入序号').Trim()
        switch ($c) {
            '1' { do_install; return }
            '2' { do_refresh_desktop; return }
            '3' { do_uninstall; return }
            '4' { info '已退出。'; return }
            default { Write-Host '请输入 1-4' }
        }
    }
}

function main {
    if ($env:OS -ne 'Windows_NT') {
        die "请在 Windows 上运行此脚本。Linux 请使用：curl -fsSL https://gui-for-cores.github.io/install.sh | bash"
    }
    if ([string]::IsNullOrEmpty($env:LOCALAPPDATA) -or [string]::IsNullOrEmpty($env:USERPROFILE)) {
        die '未找到用户目录（LOCALAPPDATA / USERPROFILE）。'
    }
    if (-not (Init-ConsoleInput)) {
        die "需要交互式终端。请在 PowerShell 中运行，或使用：irm https://gui-for-cores.github.io/install.ps1 | iex"
    }
    detect_arch
    detect_os
    info 'GUI.for.Cores 安装脚本'
    info "检测结果：架构=$($script:ARCH)    系统=$($script:OS_NAME)"
    select_app
    main_menu
}

try {
    main
} catch {
    if ($_.Exception.Message -ne 'GUI.for.Cores-install:stop') {
        Cleanup
        $host.UI.WriteErrorLine("错误：$($_.Exception.Message)")
    }
} finally {
    Cleanup
}

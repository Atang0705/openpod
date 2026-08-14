param(
    [string] $Version = "0.1.0-preview",
    [string] $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
    [string] $OutputDir = (Join-Path (Resolve-Path (Join-Path $PSScriptRoot "..")).Path "dist"),
    [string] $Cargo = "cargo"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path

# 中文說明：
# 此腳本負責建立可下載的 OpenPod portable ZIP。
# 它只打包 OpenPod 自己的 Windows binary、GUI、輔助腳本與文件；
# 不會打包 GPL AirPlay backend binary，也不會打包 GPL backend source。

function Remove-DirectoryInsideProject {
    param([string] $Path)

    # 打包前會清除舊 staging 目錄。為避免誤刪，先確認目標在專案根目錄內。
    $projectFull = (Resolve-Path -LiteralPath $ProjectRoot).Path
    if (Test-Path -LiteralPath $Path) {
        $targetFull = (Resolve-Path -LiteralPath $Path).Path
        if (-not $targetFull.StartsWith($projectFull, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Refusing to remove path outside project root: $targetFull"
        }
        Remove-Item -LiteralPath $targetFull -Recurse -Force
    }
}

if (Test-Path -LiteralPath $Cargo) {
    # 允許呼叫者指定 cargo.exe 絕對路徑；否則從 PATH 找 cargo。
    $Cargo = (Resolve-Path -LiteralPath $Cargo).Path
} else {
    $cargoCommand = Get-Command $Cargo -ErrorAction SilentlyContinue
    if (-not $cargoCommand) {
        throw "Cargo not found: $Cargo"
    }
    $Cargo = $cargoCommand.Source
}

$packageName = "OpenPod-$Version"
$stageRoot = Join-Path $OutputDir $packageName
$zipPath = Join-Path $OutputDir "$packageName-portable.zip"

Write-Host "Building release binaries..."
# 使用 release profile 產生使用者端需要的兩個 Windows 執行檔。
& $Cargo build --release -p openpod-desktop
if ($LASTEXITCODE -ne 0) {
    throw "Failed to build openpod-desktop"
}
& $Cargo build --release -p audio-capture --bin openpod-capture-stdout
if ($LASTEXITCODE -ne 0) {
    throw "Failed to build openpod-capture-stdout"
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
# 重新建立 staging 目錄，確保 ZIP 內容完全由本次腳本產生。
Remove-DirectoryInsideProject $stageRoot
if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}

$dirs = @(
    $stageRoot,
    (Join-Path $stageRoot "bin"),
    (Join-Path $stageRoot "config"),
    (Join-Path $stageRoot "scripts"),
    (Join-Path $stageRoot "work\backend"),
    (Join-Path $stageRoot "work\logs"),
    (Join-Path $stageRoot "work\source")
)
foreach ($dir in $dirs) {
    # portable 版所有狀態都留在解壓縮目錄：config 與 work 子目錄。
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
}

# 複製 OpenPod 自己的 binary；這裡不複製 work/backend 內任何產物。
Copy-Item -LiteralPath (Join-Path $ProjectRoot "target\release\openpod-desktop.exe") -Destination (Join-Path $stageRoot "bin\openpod-desktop.exe") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "target\release\openpod-capture-stdout.exe") -Destination (Join-Path $stageRoot "bin\openpod-capture-stdout.exe") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "scripts\OpenPod-Gui.ps1") -Destination (Join-Path $stageRoot "scripts\OpenPod-Gui.ps1") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "scripts\OpenPod-Gui.cmd") -Destination (Join-Path $stageRoot "OpenPod-Gui.cmd") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "scripts\Test-PortableEnvironment.ps1") -Destination (Join-Path $stageRoot "scripts\Test-PortableEnvironment.ps1") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "scripts\Prepare-Backend.ps1") -Destination (Join-Path $stageRoot "scripts\Prepare-Backend.ps1") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "scripts\wsl-build-cliairplay-lowlatency.sh") -Destination (Join-Path $stageRoot "scripts\wsl-build-cliairplay-lowlatency.sh") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "scripts\wsl-homepod-system-audio.sh") -Destination (Join-Path $stageRoot "scripts\wsl-homepod-system-audio.sh") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "LICENSE") -Destination (Join-Path $stageRoot "LICENSE") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "NOTICE") -Destination (Join-Path $stageRoot "NOTICE") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "THIRD_PARTY_NOTICES.md") -Destination (Join-Path $stageRoot "THIRD_PARTY_NOTICES.md") -Force
Copy-Item -LiteralPath (Join-Path $ProjectRoot "docs\portable-zip-guide.md") -Destination (Join-Path $stageRoot "README.txt") -Force

# settings.properties 使用相對可攜的模板，不寫入打包機器的絕對路徑。
# GUI 啟動時會依目前解壓縮位置補 project_root 與 backend 路徑。
$settingsTemplate = @(
    "capture_buffer_frames=default",
    "dacp_id=openpod-test-001",
    "homepod_ip=192.168.50.237",
    "homepod_port=7000",
    "latency_ms=500",
    "sample_rate_hz=44100"
)
$settingsTemplate | Set-Content -LiteralPath (Join-Path $stageRoot "config\settings.properties") -Encoding ASCII

# 最後壓縮整個 staging 目錄，產生可上傳到 GitHub Release 的 portable ZIP。
Compress-Archive -LiteralPath $stageRoot -DestinationPath $zipPath -CompressionLevel Optimal

Write-Host "Portable ZIP created:"
Write-Host "  $zipPath"

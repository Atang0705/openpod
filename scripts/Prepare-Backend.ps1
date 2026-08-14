param(
    [string] $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
    [int] $ColdLeadMs = 500,
    [int] $WarmLeadMs = 250,
    [int] $PacingBufferMs = 750,
    [string] $Ref = "v0.4.12"
)

$ErrorActionPreference = "Stop"

# 中文說明：
# 此腳本只在使用者按下 GUI 的 Prepare Backend 並確認後執行。
# 它會呼叫 WSL 內的 build 腳本，從上游下載/編譯 AirPlay backend，
# 並把產物放在 portable 目錄的 work/backend/。它不安裝 WSL 或 apt 套件。

$buildScript = Join-Path $ProjectRoot "scripts\wsl-build-cliairplay-lowlatency.sh"
$backend = Join-Path $ProjectRoot "work\backend\cliairplay-lowlatency-$($ColdLeadMs)ms"

function ConvertTo-WslPath {
    param([string] $Path)

    # 將 Windows 絕對路徑轉為 WSL 可用路徑，例如 C:\OpenPod -> /mnt/c/OpenPod。
    $full = (Resolve-Path -LiteralPath $Path).Path.Replace("\", "/")
    if ($full -match "^([A-Za-z]):/(.*)$") {
        return "/mnt/$($Matches[1].ToLower())/$($Matches[2])"
    }
    return $full
}

if (-not (Test-Path -LiteralPath $buildScript)) {
    throw "Missing backend build script: $buildScript"
}

$notice = @"
OpenPod will now download and build the AirPlay backend locally.

The backend source is provided by music-assistant/airplay-cli and its dependencies.
It is not bundled in the OpenPod portable ZIP.
Review the upstream license terms before redistributing backend artifacts.
"@

Write-Host $notice

# 實際下載與編譯交給 bash 腳本，讓 Windows 包裝層保持薄而可診斷。
$wslProjectRoot = ConvertTo-WslPath $ProjectRoot
& wsl.exe bash -lc "cd '$wslProjectRoot' && ./scripts/wsl-build-cliairplay-lowlatency.sh $ColdLeadMs $WarmLeadMs $PacingBufferMs $Ref"
if ($LASTEXITCODE -ne 0) {
    throw "Backend build failed with exit code $LASTEXITCODE"
}

if (-not (Test-Path -LiteralPath $backend)) {
    # 成功結束但找不到產物時，視為打包/路徑錯誤。
    throw "Backend build finished but expected artifact is missing: $backend"
}

Write-Host "Backend ready: $backend"

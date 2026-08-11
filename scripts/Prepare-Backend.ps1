param(
    [string] $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
    [int] $ColdLeadMs = 500,
    [int] $WarmLeadMs = 250,
    [int] $PacingBufferMs = 750,
    [string] $Ref = "v0.4.12"
)

$ErrorActionPreference = "Stop"

$buildScript = Join-Path $ProjectRoot "scripts\wsl-build-cliairplay-lowlatency.sh"
$backend = Join-Path $ProjectRoot "work\backend\cliairplay-lowlatency-$($ColdLeadMs)ms"

function ConvertTo-WslPath {
    param([string] $Path)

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

$wslProjectRoot = ConvertTo-WslPath $ProjectRoot
& wsl.exe bash -lc "cd '$wslProjectRoot' && ./scripts/wsl-build-cliairplay-lowlatency.sh $ColdLeadMs $WarmLeadMs $PacingBufferMs $Ref"
if ($LASTEXITCODE -ne 0) {
    throw "Backend build failed with exit code $LASTEXITCODE"
}

if (-not (Test-Path -LiteralPath $backend)) {
    throw "Backend build finished but expected artifact is missing: $backend"
}

Write-Host "Backend ready: $backend"

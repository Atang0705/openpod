param(
    [string] $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
    [string] $HomePodIp = ""
)

$ErrorActionPreference = "Stop"

try {
    $ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
} catch {
    throw "Project root does not exist: $ProjectRoot"
}

function Format-Detail {
    param([string] $Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ""
    }
    $clean = (($Text -replace "`0", "") -replace "[\x00-\x08\x0B\x0C\x0E-\x1F]", "").Trim()
    if ($clean -match "E_ACCESSDENIED") {
        return "WSL returned E_ACCESSDENIED. Run OpenPod outside restricted sandboxes and check WSL permissions."
    }
    return $clean
}

function New-Check {
    param(
        [string] $Name,
        [bool] $Ok,
        [string] $Detail,
        [string] $Fix = ""
    )
    [ordered] @{
        name = $Name
        ok = $Ok
        detail = Format-Detail $Detail
        fix = $Fix
    }
}

function Test-Command {
    param([string] $Command)
    try {
        $null = Get-Command $Command -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

$checks = New-Object System.Collections.Generic.List[object]
$binDir = Join-Path $ProjectRoot "bin"
$backend = Join-Path $ProjectRoot "work\backend\cliairplay-lowlatency-500ms"
$capture = Join-Path $binDir "openpod-capture-stdout.exe"
$desktop = Join-Path $binDir "openpod-desktop.exe"
$devCapture = Join-Path $ProjectRoot "target\debug\openpod-capture-stdout.exe"
$devDesktop = Join-Path $ProjectRoot "target\debug\openpod-desktop.exe"

$checks.Add((New-Check "Windows 11" ([Environment]::OSVersion.Version.Build -ge 22000) "Build $([Environment]::OSVersion.Version.Build)" "Use Windows 11 for the MVP portable build."))
$checks.Add((New-Check "openpod-desktop.exe" ((Test-Path -LiteralPath $desktop) -or (Test-Path -LiteralPath $devDesktop)) "$desktop or $devDesktop" "Recreate the portable ZIP from a release build."))
$checks.Add((New-Check "openpod-capture-stdout.exe" ((Test-Path -LiteralPath $capture) -or (Test-Path -LiteralPath $devCapture)) "$capture or $devCapture" "Recreate the portable ZIP from a release build."))
$checks.Add((New-Check "Backend" (Test-Path -LiteralPath $backend) $backend "Click Prepare Backend after WSL2 Ubuntu and build tools are ready."))

if (-not (Test-Command "wsl.exe")) {
    $checks.Add((New-Check "WSL" $false "wsl.exe was not found" "Run in elevated PowerShell: wsl --install -d Ubuntu"))
} else {
    $wslStatus = (& wsl.exe --status 2>&1) -join "`n"
    $checks.Add((New-Check "WSL" ($LASTEXITCODE -eq 0) $wslStatus "Run in elevated PowerShell: wsl --install -d Ubuntu"))

    $wslList = (& wsl.exe -l -v 2>&1) -join "`n"
    $hasUbuntu = $wslList -match "Ubuntu"
    $isWsl2 = $wslList -match "Ubuntu.*\s2\s"
    $checks.Add((New-Check "Ubuntu WSL2" ($hasUbuntu -and $isWsl2) $wslList "Run in elevated PowerShell: wsl --install -d Ubuntu"))

    $toolCheck = (& wsl.exe bash -lc "missing=0; for tool in bash git make gcc g++ perl tar pkg-config; do command -v `$tool >/dev/null 2>&1 || { echo missing:`$tool; missing=1; }; done; exit `$missing" 2>&1) -join "`n"
    $checks.Add((New-Check "WSL build tools" ($LASTEXITCODE -eq 0) $toolCheck "Run in Ubuntu: sudo apt-get update && sudo apt-get install -y build-essential git pkg-config perl tar"))
}

if ($HomePodIp.Trim().Length -gt 0) {
    try {
        $tcp = Test-NetConnection -ComputerName $HomePodIp -Port 7000 -InformationLevel Quiet -WarningAction SilentlyContinue
        $checks.Add((New-Check "HomePod :7000" ([bool] $tcp) $HomePodIp "Check HomePod IP, Wi-Fi, and Windows firewall/network profile."))
    } catch {
        $checks.Add((New-Check "HomePod :7000" $false $_.Exception.Message "Check HomePod IP, Wi-Fi, and Windows firewall/network profile."))
    }
}

$ok = -not ($checks | Where-Object { -not $_.ok })
[ordered] @{
    ok = $ok
    projectRoot = $ProjectRoot
    checks = $checks
} | ConvertTo-Json -Depth 5

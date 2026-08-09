param(
    [string] $VendorDir = "work\vendor"
)

$ErrorActionPreference = "Stop"

$airplayDir = Join-Path $VendorDir "airplay-cli"
$libraopDownloadDir = Join-Path $VendorDir "libraop-download"
$libraopTargetDir = Join-Path $airplayDir "libraop"

New-Item -ItemType Directory -Force -Path $VendorDir | Out-Null

if (-not (Test-Path -LiteralPath (Join-Path $airplayDir "src"))) {
    git clone https://github.com/music-assistant/airplay-cli.git $airplayDir
}

if (-not (Test-Path -LiteralPath (Join-Path $libraopDownloadDir "src"))) {
    git clone https://github.com/philippe44/libraop.git $libraopDownloadDir
}

New-Item -ItemType Directory -Force -Path $libraopTargetDir | Out-Null
Copy-Item -Path (Join-Path $libraopDownloadDir "*") -Destination $libraopTargetDir -Recurse -Force

if (-not (Test-Path -LiteralPath (Join-Path $libraopTargetDir "src"))) {
    throw "libraop source was not copied correctly"
}

Write-Host "Prepared airplay-cli fallback source:"
Write-Host "  $airplayDir"

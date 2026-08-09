param(
    [string] $VendorDir = "work\vendor"
)

$ErrorActionPreference = "Stop"

$airplayDir = Join-Path $VendorDir "airplay-cli"
$libraopDownloadDir = Join-Path $VendorDir "libraop-download"
$libraopTargetDir = Join-Path $airplayDir "libraop"
$libraopSubmodules = @(
    @{ Path = "curve25519"; Url = "https://github.com/philippe44/curve25519" },
    @{ Path = "libopenssl"; Url = "https://github.com/Philippe44/libopenssl" },
    @{ Path = "libcodecs"; Url = "https://github.com/Philippe44/libcodecs" },
    @{ Path = "libmdns"; Url = "https://github.com/philippe44/libmdns" },
    @{ Path = "dmap-parser"; Url = "https://github.com/philippe44/dmap-parser" },
    @{ Path = "crosstools"; Url = "https://github.com/philippe44/crosstools" },
    @{ Path = "libpthreads4w"; Url = "https://github.com/philippe44/libpthreads4w" }
)

New-Item -ItemType Directory -Force -Path $VendorDir | Out-Null

if (-not (Test-Path -LiteralPath (Join-Path $airplayDir "src"))) {
    git clone https://github.com/music-assistant/airplay-cli.git $airplayDir
}

if (-not (Test-Path -LiteralPath (Join-Path $libraopDownloadDir "src"))) {
    git clone https://github.com/philippe44/libraop.git $libraopDownloadDir
}

foreach ($submodule in $libraopSubmodules) {
    $submoduleDir = Join-Path $libraopDownloadDir $submodule.Path
    if (-not (Test-Path -LiteralPath (Join-Path $submoduleDir ".git"))) {
        if (Test-Path -LiteralPath $submoduleDir) {
            $hasContent = @(Get-ChildItem -LiteralPath $submoduleDir -Force -ErrorAction SilentlyContinue).Count -gt 0
            if ($hasContent) {
                Write-Host "Skipping existing non-git submodule directory: $submoduleDir"
                continue
            }
        }

        git clone $submodule.Url $submoduleDir
    }
}

New-Item -ItemType Directory -Force -Path $libraopTargetDir | Out-Null
Copy-Item -Path (Join-Path $libraopDownloadDir "*") -Destination $libraopTargetDir -Recurse -Force

if (-not (Test-Path -LiteralPath (Join-Path $libraopTargetDir "src"))) {
    throw "libraop source was not copied correctly"
}

if (-not (Test-Path -LiteralPath (Join-Path $libraopTargetDir "crosstools\src\platform.h"))) {
    throw "libraop crosstools submodule is missing platform.h"
}

Write-Host "Prepared airplay-cli fallback source:"
Write-Host "  $airplayDir"

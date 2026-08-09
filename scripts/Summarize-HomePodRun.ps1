param(
    [string] $LogDir = "work\test-runs"
)

$ErrorActionPreference = "Stop"

$logs = Get-ChildItem -LiteralPath $LogDir -Filter "*.stderr.log" |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 10

foreach ($log in $logs) {
    Write-Host ""
    Write-Host $log.Name
    Select-String -LiteralPath $log.FullName -Pattern `
        "\[STATUS\] route", `
        "\[STATUS\] latency", `
        "\[STATUS\] audio buffered_ms=", `
        "\[STATUS\] started", `
        "lead_ms=", `
        "warm_lead_ms=", `
        "underrun", `
        "stalled", `
        "reanchor", `
        "error" |
        ForEach-Object { $_.Line }
}

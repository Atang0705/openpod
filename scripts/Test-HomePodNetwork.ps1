param(
    [Parameter(Mandatory = $true)]
    [string] $HomePodIp,

    [int] $Port = 7000,

    [int] $TimeoutMs = 5000
)

$ErrorActionPreference = "Stop"

Write-Host "OpenPod HomePod network probe"
Write-Host "Target: $HomePodIp`:$Port"

$tcp = Test-NetConnection -ComputerName $HomePodIp -Port $Port
if (-not $tcp.TcpTestSucceeded) {
    Write-Error "TCP connection to $HomePodIp`:$Port failed"
}

Write-Host "TCP ${Port}: open"

$client = [System.Net.Sockets.TcpClient]::new()
try {
    $client.ReceiveTimeout = $TimeoutMs
    $client.SendTimeout = $TimeoutMs
    $client.Connect($HomePodIp, $Port)

    $stream = $client.GetStream()
    $stream.ReadTimeout = $TimeoutMs

    $writer = [System.IO.StreamWriter]::new($stream, [System.Text.Encoding]::ASCII)
    $writer.NewLine = "`r`n"
    $writer.Write("OPTIONS * RTSP/1.0`r`nCSeq: 1`r`nUser-Agent: OpenPod-Probe/0.1`r`n`r`n")
    $writer.Flush()

    $buffer = New-Object byte[] 4096
    $read = $stream.Read($buffer, 0, $buffer.Length)
    $response = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $read)

    Write-Host "RTSP response:"
    Write-Host $response

    if ($response -notmatch "RTSP/1.0 200 OK") {
        Write-Error "Unexpected RTSP response from $HomePodIp`:$Port"
    }

    if ($response -notmatch "Server:\s*AirTunes") {
        Write-Warning "RTSP server did not identify as AirTunes"
    }
} finally {
    $client.Close()
}

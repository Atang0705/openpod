param(
    [string] $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
    [string] $ConfigPath
)

$ErrorActionPreference = "Stop"

# 中文說明：
# 這是 OpenPod 目前的 Windows Forms 圖形介面。它不直接播放聲音，
# 而是負責編輯設定、顯示環境檢查結果、呼叫 openpod-desktop.exe 啟停串流，
# 以及在使用者確認後啟動 backend 下載/編譯流程。

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# portable ZIP 預設把設定留在解壓縮目錄的 config/settings.properties。
# 若開發者手動傳入 -ConfigPath，則使用指定位置。
if (-not $ConfigPath) {
    $ConfigPath = Join-Path $ProjectRoot "config\settings.properties"
}

# 優先使用 portable ZIP 的 bin/openpod-desktop.exe；
# 若不存在，退回開發環境的 target/debug/openpod-desktop.exe。
$DesktopExe = Join-Path $ProjectRoot "bin\openpod-desktop.exe"
if (-not (Test-Path -LiteralPath $DesktopExe)) {
    $DesktopExe = Join-Path $ProjectRoot "target\debug\openpod-desktop.exe"
}
$EnvironmentScript = Join-Path $ProjectRoot "scripts\Test-PortableEnvironment.ps1"
$PrepareBackendScript = Join-Path $ProjectRoot "scripts\Prepare-Backend.ps1"
$streamProcess = $null

function Show-OpenPodError {
    param([string] $Message)
    # 統一錯誤顯示，避免每個按鈕事件重複 MessageBox 程式碼。
    [System.Windows.Forms.MessageBox]::Show($Message, "OpenPod", "OK", "Error") | Out-Null
}

function Invoke-OpenPod {
    param([string[]] $Arguments)

    # 所有 GUI 對核心控制程式的呼叫都經過這裡。
    # 固定帶入 --config，確保 portable 模式不會寫到使用者 AppData。
    if (-not (Test-Path -LiteralPath $DesktopExe)) {
        throw "Missing desktop app. Expected bin\openpod-desktop.exe in portable builds, or target\debug\openpod-desktop.exe in development builds."
    }

    $allArgs = @("--config", $ConfigPath) + $Arguments
    $output = & $DesktopExe @allArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ($output -join [Environment]::NewLine)
    }
    return ($output -join [Environment]::NewLine)
}

function Read-OpenPodSettings {
    # init 會在設定檔不存在時建立；project_root 每次啟動都重寫成目前解壓目錄，
    # 避免 ZIP 搬移後仍指向打包機器或舊資料夾。
    Invoke-OpenPod @("init") | Out-Null
    Invoke-OpenPod @("set", "project_root", $ProjectRoot) | Out-Null

    $text = Invoke-OpenPod @("show")
    $settings = @{}

    # openpod-desktop show 輸出 key=value，這裡轉成 hashtable 供表單欄位使用。
    foreach ($line in ($text -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith("#")) {
            continue
        }
        $parts = $line.Split("=", 2)
        if ($parts.Count -eq 2) {
            $settings[$parts[0]] = $parts[1]
        }
    }

    # 若 backend 路徑不是目前 ProjectRoot 底下，視為舊設定或打包機器路徑，
    # 自動修正為 portable 目錄內的 work/backend/cliairplay-lowlatency-500ms。
    $localBackend = Join-Path $ProjectRoot "work\backend\cliairplay-lowlatency-500ms"
    if (-not $settings.ContainsKey("cliairplay_bin") -or -not $settings["cliairplay_bin"].StartsWith($ProjectRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        Invoke-OpenPod @("set", "cliairplay_bin", $localBackend) | Out-Null
        $settings["cliairplay_bin"] = $localBackend
    }

    return $settings
}

function Set-OpenPodSetting {
    param(
        [string] $Key,
        [string] $Value
    )
    # 單一欄位儲存入口；實際驗證由 Rust AppSettings 負責。
    Invoke-OpenPod @("set", $Key, $Value) | Out-Null
}

function New-Label {
    param(
        [string] $Text,
        [int] $X,
        [int] $Y
    )
    # 小型 UI helper，讓表單配置保持一致。
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, $Y)
    $label.Size = New-Object System.Drawing.Size(150, 22)
    return $label
}

function New-TextBox {
    param(
        [int] $X,
        [int] $Y,
        [int] $Width = 330
    )
    # 建立固定高度文字框；寬度依欄位需求調整。
    $box = New-Object System.Windows.Forms.TextBox
    $box.Location = New-Object System.Drawing.Point($X, $Y)
    $box.Size = New-Object System.Drawing.Size($Width, 24)
    return $box
}

$form = New-Object System.Windows.Forms.Form
# 主要表單：上半部是設定欄位，中段是控制按鈕，下半部是命令與環境檢查輸出。
$form.Text = "OpenPod"
$form.StartPosition = "CenterScreen"
$form.ClientSize = New-Object System.Drawing.Size(760, 620)
$form.MinimumSize = New-Object System.Drawing.Size(760, 620)

$font = New-Object System.Drawing.Font("Segoe UI", 9)
$form.Font = $font

$ipBox = New-TextBox 180 24
$portBox = New-TextBox 180 60 120
$sampleRateBox = New-TextBox 180 96 120
$latencyBox = New-TextBox 180 132 120
$captureBufferBox = New-TextBox 180 168 120
$dacpBox = New-TextBox 180 204
$backendBox = New-TextBox 180 240 480

$browseBackendButton = New-Object System.Windows.Forms.Button
$browseBackendButton.Text = "Browse"
$browseBackendButton.Location = New-Object System.Drawing.Point(670, 238)
$browseBackendButton.Size = New-Object System.Drawing.Size(70, 28)

$commandBox = New-Object System.Windows.Forms.TextBox
$commandBox.Location = New-Object System.Drawing.Point(20, 370)
$commandBox.Size = New-Object System.Drawing.Size(720, 80)
$commandBox.Multiline = $true
$commandBox.ScrollBars = "Vertical"
$commandBox.ReadOnly = $true

$environmentBox = New-Object System.Windows.Forms.TextBox
$environmentBox.Location = New-Object System.Drawing.Point(20, 460)
$environmentBox.Size = New-Object System.Drawing.Size(720, 110)
$environmentBox.Multiline = $true
$environmentBox.ScrollBars = "Vertical"
$environmentBox.ReadOnly = $true

$statusLabel = New-Object System.Windows.Forms.Label
$statusLabel.Text = "Ready"
$statusLabel.Location = New-Object System.Drawing.Point(20, 580)
$statusLabel.Size = New-Object System.Drawing.Size(720, 24)

$saveButton = New-Object System.Windows.Forms.Button
$saveButton.Text = "Save"
$saveButton.Location = New-Object System.Drawing.Point(20, 286)
$saveButton.Size = New-Object System.Drawing.Size(90, 30)

$startButton = New-Object System.Windows.Forms.Button
$startButton.Text = "Start"
$startButton.Location = New-Object System.Drawing.Point(120, 286)
$startButton.Size = New-Object System.Drawing.Size(90, 30)

$stopButton = New-Object System.Windows.Forms.Button
$stopButton.Text = "Stop"
$stopButton.Location = New-Object System.Drawing.Point(220, 286)
$stopButton.Size = New-Object System.Drawing.Size(90, 30)

$commandButton = New-Object System.Windows.Forms.Button
$commandButton.Text = "Command"
$commandButton.Location = New-Object System.Drawing.Point(320, 286)
$commandButton.Size = New-Object System.Drawing.Size(90, 30)

$reloadButton = New-Object System.Windows.Forms.Button
$reloadButton.Text = "Reload"
$reloadButton.Location = New-Object System.Drawing.Point(420, 286)
$reloadButton.Size = New-Object System.Drawing.Size(90, 30)

$checkButton = New-Object System.Windows.Forms.Button
$checkButton.Text = "Check"
$checkButton.Location = New-Object System.Drawing.Point(520, 286)
$checkButton.Size = New-Object System.Drawing.Size(90, 30)

$prepareBackendButton = New-Object System.Windows.Forms.Button
$prepareBackendButton.Text = "Prepare Backend"
$prepareBackendButton.Location = New-Object System.Drawing.Point(620, 286)
$prepareBackendButton.Size = New-Object System.Drawing.Size(120, 30)

$form.Controls.AddRange(@(
    (New-Label "HomePod IP" 20 26), $ipBox,
    (New-Label "Port" 20 62), $portBox,
    (New-Label "Sample Rate" 20 98), $sampleRateBox,
    (New-Label "Latency ms" 20 134), $latencyBox,
    (New-Label "Capture Buffer" 20 170), $captureBufferBox,
    (New-Label "DACP ID" 20 206), $dacpBox,
    (New-Label "cliairplay backend" 20 242), $backendBox, $browseBackendButton,
    $saveButton, $startButton, $stopButton, $commandButton, $reloadButton,
    $checkButton, $prepareBackendButton,
    $commandBox, $environmentBox, $statusLabel
))

function Load-SettingsIntoForm {
    try {
        # 從設定檔讀取目前值並填入 GUI 欄位。
        $settings = Read-OpenPodSettings
        $ipBox.Text = $settings["homepod_ip"]
        $portBox.Text = $settings["homepod_port"]
        $sampleRateBox.Text = $settings["sample_rate_hz"]
        $latencyBox.Text = $settings["latency_ms"]
        $captureBufferBox.Text = $settings["capture_buffer_frames"]
        $dacpBox.Text = $settings["dacp_id"]
        $backendBox.Text = $settings["cliairplay_bin"]
        $statusLabel.Text = "Loaded settings from $ConfigPath"
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
}

function Test-OpenPodEnvironment {
    # 呼叫獨立環境檢查腳本，輸出 JSON 後轉回 PowerShell 物件。
    # 這個檢查只報告狀態與修復指令，不自動安裝 WSL 或 apt 套件。
    if (-not (Test-Path -LiteralPath $EnvironmentScript)) {
        throw "Missing environment check script: $EnvironmentScript"
    }

    $json = & powershell -NoProfile -ExecutionPolicy Bypass -File $EnvironmentScript -ProjectRoot $ProjectRoot -HomePodIp $ipBox.Text.Trim()
    if ($LASTEXITCODE -ne 0) {
        throw ($json -join [Environment]::NewLine)
    }
    return (($json -join [Environment]::NewLine) | ConvertFrom-Json)
}

function Format-EnvironmentReport {
    param($Report)

    # 將 JSON check 結果轉成使用者可讀的多行文字。
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($check in $Report.checks) {
        $mark = if ($check.ok) { "OK" } else { "MISSING" }
        $lines.Add("[$mark] $($check.name): $($check.detail)")
        if (-not $check.ok -and $check.fix) {
            $lines.Add("  Fix: $($check.fix)")
        }
    }
    return ($lines -join [Environment]::NewLine)
}

function Refresh-EnvironmentReport {
    # 更新環境檢查文字框，並依照缺項決定 Prepare Backend 是否可按。
    # Backend 缺失是 Prepare Backend 要處理的目標，所以不會因此停用按鈕。
    $report = Test-OpenPodEnvironment
    $environmentBox.Text = Format-EnvironmentReport $report
    $prepareBackendButton.Enabled = -not [bool]($report.checks | Where-Object {
        (-not $_.ok) -and $_.name -ne "Backend" -and $_.name -ne "HomePod :7000"
    })
    return $report
}

function Save-SettingsFromForm {
    # 將所有可編輯欄位寫回 settings.properties。
    # Start、Command、Check 前都會先保存，確保命令使用最新畫面值。
    Set-OpenPodSetting "homepod_ip" $ipBox.Text.Trim()
    Set-OpenPodSetting "homepod_port" $portBox.Text.Trim()
    Set-OpenPodSetting "sample_rate_hz" $sampleRateBox.Text.Trim()
    Set-OpenPodSetting "latency_ms" $latencyBox.Text.Trim()
    Set-OpenPodSetting "capture_buffer_frames" $captureBufferBox.Text.Trim()
    Set-OpenPodSetting "dacp_id" $dacpBox.Text.Trim()
    Set-OpenPodSetting "cliairplay_bin" $backendBox.Text.Trim()
}

$browseBackendButton.Add_Click({
    # 允許進階使用者手動指定已編譯好的 backend。
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = "Select cliairplay backend"
    $dialog.InitialDirectory = Join-Path $ProjectRoot "work\backend"
    $dialog.Filter = "All files (*.*)|*.*"
    if ($dialog.ShowDialog() -eq "OK") {
        $backendBox.Text = $dialog.FileName
    }
})

$saveButton.Add_Click({
    # 只儲存設定，不啟動任何外部程序。
    try {
        Save-SettingsFromForm
        $statusLabel.Text = "Settings saved."
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
})

$commandButton.Add_Click({
    # 顯示實際會執行的 WSL 命令，方便診斷路徑與參數。
    try {
        Save-SettingsFromForm
        $commandBox.Text = Invoke-OpenPod @("command")
        $statusLabel.Text = "Command generated."
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
})

$reloadButton.Add_Click({
    # 放棄畫面未儲存變更，重新從設定檔載入。
    Load-SettingsIntoForm
})

$checkButton.Add_Click({
    # 手動重新跑環境檢查；缺 WSL/build tools 時只顯示修復指令。
    try {
        Save-SettingsFromForm
        $report = Refresh-EnvironmentReport
        $statusLabel.Text = if ($report.ok) { "Environment OK." } else { "Environment needs attention." }
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
})

$prepareBackendButton.Add_Click({
    # 使用者明確確認後，才會下載並編譯 GPL backend。
    # portable ZIP 本身不包含 GPL backend binary/source。
    try {
        Save-SettingsFromForm
        $answer = [System.Windows.Forms.MessageBox]::Show(
            "OpenPod will download and build the GPL-licensed AirPlay backend locally. The backend is not bundled in the portable ZIP. Continue?",
            "Prepare Backend",
            "YesNo",
            "Question"
        )
        if ($answer -ne "Yes") {
            return
        }
        if (-not (Test-Path -LiteralPath $PrepareBackendScript)) {
            throw "Missing backend preparation script: $PrepareBackendScript"
        }
        $statusLabel.Text = "Preparing backend..."
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $PrepareBackendScript -ProjectRoot $ProjectRoot 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw ($output -join [Environment]::NewLine)
        }
        $backendPath = Join-Path $ProjectRoot "work\backend\cliairplay-lowlatency-500ms"
        $backendBox.Text = $backendPath
        Set-OpenPodSetting "cliairplay_bin" $backendPath
        $environmentBox.Text = ($output -join [Environment]::NewLine)
        $statusLabel.Text = "Backend prepared."
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
})

$startButton.Add_Click({
    # 背景啟動 openpod-desktop.exe start。GUI 只追蹤這次啟動的 process handle。
    try {
        Save-SettingsFromForm
        if ($streamProcess -and -not $streamProcess.HasExited) {
            $statusLabel.Text = "Streaming is already running. PID $($streamProcess.Id)"
            return
        }
        $arguments = @("--config", $ConfigPath, "start")
        $streamProcess = Start-Process -FilePath $DesktopExe -ArgumentList $arguments -PassThru -WindowStyle Hidden
        $statusLabel.Text = "Streaming started. PID $($streamProcess.Id)"
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
})

$stopButton.Add_Click({
    # 先要求 backend 正常 DISCONNECT；若 GUI 啟動的 wrapper 程序未退出，再做本地清理。
    try {
        Invoke-OpenPod @("stop") | Out-Null
        if ($streamProcess -and -not $streamProcess.HasExited) {
            if (-not $streamProcess.WaitForExit(2500)) {
                $streamProcess.Kill()
            }
        }
        $statusLabel.Text = "Stop requested."
    } catch {
        Show-OpenPodError $_.Exception.Message
    }
})

$form.Add_FormClosing({
    # 關閉 GUI 前若串流仍在跑，詢問是否一併停止，避免背景留著播放程序。
    if ($streamProcess -and -not $streamProcess.HasExited) {
        $answer = [System.Windows.Forms.MessageBox]::Show("Streaming is still running. Stop it before closing?", "OpenPod", "YesNo", "Question")
        if ($answer -eq "Yes") {
            try {
                Invoke-OpenPod @("stop") | Out-Null
            } catch {
                Show-OpenPodError $_.Exception.Message
            }
        }
    }
})

Load-SettingsIntoForm
try {
    # 啟動時自動跑一次環境檢查，讓使用者立即知道缺哪些條件。
    Refresh-EnvironmentReport | Out-Null
} catch {
    $environmentBox.Text = $_.Exception.Message
}
[System.Windows.Forms.Application]::Run($form)

# OpenPod Portable Preview Guide / OpenPod 免安裝預覽版操作手冊

## English

OpenPod Portable Preview streams the Windows default audio output to one HomePod or HomePod mini through a local WSL2 Ubuntu backend build.

### Requirements

- Windows 11.
- WSL2 with Ubuntu.
- Ubuntu build tools: `build-essential`, `git`, `pkg-config`, `perl`, and `tar`.
- A HomePod or HomePod mini on the same network.
- The HomePod IP address.

OpenPod does not require Rust on the user's machine. The portable ZIP includes OpenPod's Windows binaries.

### Important License Boundary

The portable ZIP does not include the GPL-licensed AirPlay backend binary or source code.

When you click `Prepare Backend`, OpenPod downloads and builds the backend locally on your machine from upstream sources. Review the upstream license terms before redistributing any generated backend artifact.

### Unsigned Preview Build

This MVP portable ZIP is not code-signed. Windows may show SmartScreen or unknown publisher warnings. Only use builds from the official project release page or a trusted local build.

### Quick Start

1. Extract `OpenPod-*-portable.zip`.
2. Double-click `OpenPod-Gui.cmd`.
3. Enter the HomePod IP address.
4. Click `Check`.
5. If WSL or build tools are missing, follow the shown command.
6. Click `Prepare Backend`.
7. Click `Start`.
8. Click `Stop` to disconnect.

### Fix Commands

Install Ubuntu WSL2 from elevated PowerShell:

```powershell
wsl --install -d Ubuntu
```

Install Ubuntu build tools:

```bash
sudo apt-get update
sudo apt-get install -y build-essential git pkg-config perl tar
```

### Portable Data Layout

All app state stays inside the extracted folder:

```text
config/settings.properties
work/backend/
work/logs/
work/source/
```

Delete the extracted OpenPod folder to remove the portable app and its local state.

## 繁體中文

OpenPod 免安裝預覽版會透過本機 WSL2 Ubuntu 編譯出的 backend，將 Windows 預設輸出裝置的系統聲音串流到一台 HomePod 或 HomePod mini。

### 系統需求

- Windows 11。
- WSL2 + Ubuntu。
- Ubuntu build tools：`build-essential`、`git`、`pkg-config`、`perl`、`tar`。
- HomePod 或 HomePod mini 必須與電腦在同一網段。
- 需要知道 HomePod IP 位址。

使用者端不需要安裝 Rust。portable ZIP 內已包含 OpenPod 自己的 Windows 執行檔。

### 重要授權邊界

portable ZIP 不包含 GPL 授權的 AirPlay backend binary，也不包含 GPL backend 原始碼。

當你按下 `Prepare Backend`，OpenPod 會在你的電腦本機從上游來源下載並編譯 backend。若你要再散布產生出的 backend artifact，請先確認上游授權條款。

### 未簽章預覽版

這個 MVP portable ZIP 尚未做程式碼簽章。Windows 可能顯示 SmartScreen 或未知發行者警告。請只使用官方 release 頁面或可信任來源產生的版本。

### 快速開始

1. 解壓縮 `OpenPod-*-portable.zip`。
2. 雙擊 `OpenPod-Gui.cmd`。
3. 輸入 HomePod IP 位址。
4. 按 `Check`。
5. 如果缺 WSL 或 build tools，依照畫面顯示的指令修復。
6. 按 `Prepare Backend`。
7. 按 `Start` 開始播放。
8. 按 `Stop` 中斷串流。

### 修復指令

在系統管理員 PowerShell 安裝 Ubuntu WSL2：

```powershell
wsl --install -d Ubuntu
```

在 Ubuntu 安裝 build tools：

```bash
sudo apt-get update
sudo apt-get install -y build-essential git pkg-config perl tar
```

### Portable 資料位置

所有設定與產生檔案都留在解壓縮資料夾內：

```text
config/settings.properties
work/backend/
work/logs/
work/source/
```

刪除整個 OpenPod 解壓縮資料夾，就能移除 portable app 與本機狀態。

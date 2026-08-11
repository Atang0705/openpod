# OpenPod Desktop

This directory contains the desktop wrapper entry point.

The current MVP is a Windows command app that persists the HomePod streaming settings and launches the proven WSL AirPlay 2 pipeline. This keeps the runtime path usable while the Tauri tray/settings UI is still being built.

## Commands

Build the desktop wrapper:

```powershell
C:\Users\eric7\.cargo\bin\cargo.exe build -p openpod-desktop
```

Create the default settings file:

```powershell
.\target\debug\openpod-desktop.exe init
```

Show settings:

```powershell
.\target\debug\openpod-desktop.exe show
```

Update the tunable streaming parameters:

```powershell
.\target\debug\openpod-desktop.exe set homepod_ip 192.168.50.237
.\target\debug\openpod-desktop.exe set sample_rate_hz 44100
.\target\debug\openpod-desktop.exe set latency_ms 500
.\target\debug\openpod-desktop.exe set capture_buffer_frames default
.\target\debug\openpod-desktop.exe set cliairplay_bin C:\Users\eric7\Documents\Codex\2026-08-09\files-mentioned-by-the-user-openpod\work\backend\cliairplay-lowlatency-500ms
```

Start streaming:

```powershell
.\target\debug\openpod-desktop.exe start
```

Print the WSL command without running it:

```powershell
.\target\debug\openpod-desktop.exe command
```

## From WSL

Use POSIX paths in WSL. Do not run PowerShell-style paths like `.\target\debug\openpod-desktop.exe`; bash treats `\` as an escape character.

Recommended WSL wrapper:

```bash
./scripts/wsl-openpod-desktop.sh init
./scripts/wsl-openpod-desktop.sh show
./scripts/wsl-openpod-desktop.sh set latency_ms 500
./scripts/wsl-openpod-desktop.sh command
./scripts/wsl-openpod-desktop.sh start
```

Direct WSL path, if needed:

```bash
./target/debug/openpod-desktop.exe show
```

## Graphical Wrapper

Launch the Windows Forms control panel from PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\OpenPod-Gui.ps1
```

Or double-click:

```text
scripts\OpenPod-Gui.cmd
```

The GUI edits the same settings as `openpod-desktop.exe`, starts streaming in the background, sends `ACTION=DISCONNECT` when stopping, and can show the exact WSL command for diagnostics.

## Portable ZIP

Create the unsigned portable preview package:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Build-PortableZip.ps1
```

The portable package keeps settings, backend artifacts, and logs inside the extracted folder. It does not bundle the GPL AirPlay backend binary or source; the GUI's `Prepare Backend` action builds it locally after user confirmation.

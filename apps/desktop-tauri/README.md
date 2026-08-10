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

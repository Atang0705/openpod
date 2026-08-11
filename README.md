# OpenPod

OpenPod is an experimental Windows-native desktop app for streaming the Windows default output device to one HomePod or HomePod mini.

This repository is intentionally starting from the backend risks before the UI:

1. Prove a sidecar AirPlay backend can pair with and stream to HomePod on Windows.
2. Prove WASAPI loopback capture is stable.
3. Wire capture to the backend process.
4. Add the Tauri tray/settings app around the working pipeline.

## Current Status

The project skeleton is in place with:

- Core AirPlay device, pairing, and connection models.
- A backend trait for process-independent streaming.
- An `airplay-cli` sidecar adapter scaffold.
- Audio capture interfaces for WASAPI implementation work.
- Diagnostics events and redaction helpers.
- A desktop wrapper command that persists streaming parameters and launches the WSL HomePod pipeline.

## Desktop MVP

Build the wrapper:

```powershell
C:\Users\eric7\.cargo\bin\cargo.exe build -p openpod-desktop
```

Initialize and inspect settings:

```powershell
.\target\debug\openpod-desktop.exe init
.\target\debug\openpod-desktop.exe show
```

Set the currently proven low-latency backend and start streaming:

```powershell
.\target\debug\openpod-desktop.exe set cliairplay_bin C:\Users\eric7\Documents\Codex\2026-08-09\files-mentioned-by-the-user-openpod\work\backend\cliairplay-lowlatency-500ms
.\target\debug\openpod-desktop.exe set latency_ms 500
.\target\debug\openpod-desktop.exe start
```

Configurable MVP settings are `homepod_ip`, `homepod_port`, `sample_rate_hz`, `latency_ms`, `capture_buffer_frames`, `dacp_id`, `cliairplay_bin`, and `project_root`.

From WSL, use the wrapper script instead of PowerShell path syntax:

```bash
./scripts/wsl-openpod-desktop.sh show
./scripts/wsl-openpod-desktop.sh start
```

Launch the graphical control panel from Windows PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\OpenPod-Gui.ps1
```

You can also double-click `scripts\OpenPod-Gui.cmd`.

## Portable Preview Packaging

OpenPod MVP is packaged as an unsigned portable ZIP for Windows 11 + WSL2 Ubuntu. The ZIP includes OpenPod's own Windows binaries, but it does not include the GPL-licensed AirPlay backend binary or source. Users prepare that backend locally from the GUI.

Build a portable ZIP from a development checkout:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Build-PortableZip.ps1
```

The package is written to `dist\OpenPod-0.1.0-preview-portable.zip`.

See the bilingual user guide: [docs/portable-zip-guide.md](docs/portable-zip-guide.md).

## Backend Note

The original MVP spec referenced `cliairplay`. That project is archived, so the MVP spike now targets `music-assistant/airplay-cli`.

`airplay-cli` is GPL-3.0. Before distributing bundled binaries, OpenPod must make a deliberate license/package decision.

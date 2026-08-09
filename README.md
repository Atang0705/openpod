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
- Tauri app placeholder.

## Backend Note

The original MVP spec referenced `cliairplay`. That project is archived, so the MVP spike now targets `music-assistant/airplay-cli`.

`airplay-cli` is GPL-3.0. Before distributing bundled binaries, OpenPod must make a deliberate license/package decision.

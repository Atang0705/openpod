# AirPlay Latency Notes

Date: 2026-08-09

## Current Observation

The WSL transient AirPlay 2 path can play Windows system audio through HomePod mini, with observed end-to-end delay around 3 seconds.

Current path:

```text
Windows default output
-> openpod-capture-stdout.exe
-> WSL bash pipe
-> cliairplay stdin
-> AirPlay 2 native transient
-> HomePod mini
```

## Primary Source Findings

`music-assistant/airplay-cli` documents that all streaming protocols receive raw interleaved PCM over process stdin and use `--cmdpipe` for runtime control. The same README says the input format is selected with `--samplerate`, `--bitdepth`, and `--channels`, defaulting to s16le 44100 stereo.

Source: https://github.com/music-assistant/airplay-cli/blob/main/README.md

The `START_UNIX_MS=0` plus `ACTION=START` contract starts as soon as the transport can honor it, but the backend may correct the requested instant forward to the earliest feasible instant. It reports the true scheduled instant in `[STATUS] started`.

Source: https://github.com/music-assistant/airplay-cli/blob/main/README.md

The README identifies `--latency <ms>` as playback lead/buffer. Default is 2000 ms, described as the AirPlay-standard 2 seconds, and the value is clamped into the device-reported window. The effective value is reported in `[STATUS] latency ...`.

Source: https://github.com/music-assistant/airplay-cli/blob/main/README.md

The README says delivery is not gated on start time: frames are released ahead of each deadline up to the receiver buffer window, either the device-reported `latencyMax` or 1.75 seconds when not reported.

Source: https://github.com/music-assistant/airplay-cli/blob/main/README.md

## Immediate Changes

Both WSL smoke scripts now pass `--latency` explicitly:

- `scripts/wsl-homepod-system-audio.sh <ip> <sample_rate> <latency_ms>`
- `scripts/wsl-homepod-transient-smoke.sh <ip> <duration_seconds> <latency_ms>`

Default requested latency is now `500` ms instead of the `cliairplay` default of `2000` ms.

## Test Matrix

Run system-audio tests in this order:

```bash
./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 1500
./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 1000
./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 750
./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 500
./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 300
```

For each run, record:

- Human-observed delay.
- Whether audio glitches.
- `[STATUS] latency ...` line.
- `[STATUS] started ...` line.
- Whether `cliairplay` clamps the requested lead upward.

## Likely Practical Limit

Sub-500 ms may not be reliable on HomePod because AirPlay is designed around buffered, synchronized playback rather than low-latency live monitoring. The first target is to reduce observed delay from around 3 seconds to around 1 second without underruns.

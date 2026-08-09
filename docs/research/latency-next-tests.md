# Latency Next Tests

Date: 2026-08-09

## Current Findings

- Lowering runtime `--latency` did not change the observed delay.
- Waiting for `[STATUS] audio buffered_ms=` before `ACTION=START` did not change the observed delay.
- RAOP path connected poorly and produced no sound; native AirPlay 2 transient remains the working path.
- Recent native AP2 logs still show the fixed cold lead behavior identified in source research.

## Next Hypothesis

The dominant delay is likely inside `cliairplay` native AP2 scheduling, especially the fixed `cfg.lead_ms = 2000` cold-start lead and related pacing defaults.

## Patched Backend Test

Build a low-latency experimental `cliairplay` inside WSL:

```bash
cd /mnt/c/Users/eric7/Documents/Codex/2026-08-09/files-mentioned-by-the-user-openpod
chmod +x scripts/wsl-build-cliairplay-lowlatency.sh
./scripts/wsl-build-cliairplay-lowlatency.sh 500 250 750 v0.4.12
```

The script clones and builds upstream source under WSL's Linux filesystem by
default:

```bash
~/.cache/openpod/airplay-cli-lowlatency-500
```

This is intentional. Cloning under `/mnt/c/...` can fail with `.git/config.lock`
`Operation not permitted` because Git tries to chmod lock files on the Windows
mounted filesystem.

If WSL lacks build tools:

```bash
sudo apt-get update
sudo apt-get install -y build-essential git pkg-config
./scripts/wsl-build-cliairplay-lowlatency.sh 500 250 750 v0.4.12
```

Then stream with the patched binary:

```bash
CLIAIRPLAY_BIN="$PWD/work/backend/cliairplay-lowlatency-500ms" \
  ./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 500 default
```

If stable and lower latency, test more aggressive builds:

```bash
./scripts/wsl-build-cliairplay-lowlatency.sh 300 150 500 v0.4.12
CLIAIRPLAY_BIN="$PWD/work/backend/cliairplay-lowlatency-300ms" \
  ./scripts/wsl-homepod-system-audio.sh 192.168.50.237 44100 300 default
```

## What To Record

After each run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\Summarize-HomePodRun.ps1
```

Record:

- observed delay;
- whether audio is stable;
- `[STATUS] latency lead_ms=... warm_lead_ms=...`;
- whether HomePod clamps lead back upward;
- any pops, reconnects, underruns, or stalls.

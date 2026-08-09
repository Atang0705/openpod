# airplay-cli / cliairplay AirPlay 2 latency research

Date: 2026-08-09

Scope: latency-reduction options for `music-assistant/airplay-cli` / `cliairplay` streaming to HomePod, using primary sources only. Source snapshot inspected locally: `music-assistant/airplay-cli` commit `7ebc519884cbb5dd5e15cf92138e68dea00f5a8b`.

## Current OpenPod observation

The working HomePod run is native AirPlay 2 transient pairing over NTP timing:

```text
[STATUS] route protocol=airplay2 flow=native timing=ntp buffered=0
[STATUS] latency lead_ms=2000 device_min_frames=0 device_max_frames=0 device_render_ms=70 warm_lead_ms=600
[STATUS] clock_ready mode=ntp state=cold streak_ms=0 exchanges=0 ready_in_ms=0 ready_at_unix_ms=0
```

Interpretation:

- The effective cold-start playback lead is currently 2000 ms.
- The native AP2 warm splice queue depth is currently 600 ms.
- HomePod reported `arrivalToRenderLatencyMs=70`, but cliairplay treats this as informational and does not apply it to scheduling.
- The current route is NTP, not PTP, so PTP clock-acquisition behavior is not the source of the measured steady-state delay in this run.

## Findings

### Streaming model and command pipe

`cliairplay` uses stdin for raw interleaved PCM and requires `--cmdpipe` for runtime commands and metadata. `START_UNIX_MS=<ms>` followed by `ACTION=START` schedules the first sample at that Unix epoch millisecond; `START_UNIX_MS=0` is corrected to the earliest feasible instant. The README says the correction floor is 250 ms for native AirPlay 2 and 200 ms for RAOP. Sources: [README command contract](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L52-L70), [runtime commands](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L221-L249), [cmdpipe START handler](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/cliairplay.c#L722-L754).

Practical implication: for live system audio, always feed PCM continuously and issue `START_UNIX_MS=0` / `ACTION=START` as soon as `[STATUS] connected` and the first `[STATUS] audio buffered_ms=...` appear. Scheduling a future `START_UNIX_MS` adds intentional delay.

### `--latency` behavior in the inspected source

There is a documentation/code mismatch worth tracking. The README says `--latency <ms>` is playback lead / buffer with default 2000 ms, clamped into the device-reported window. Source: [README options](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L111-L113), [CLI option table](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L178-L178).

In the inspected `main` source, however, `cfg.lead_ms` is initialized to 2000 and is described as fixed with no external knob; `--latency` is parsed into `cfg.splice_depth_ms`, and `cfg.splice_depth_ms` is passed to `ap2cl_set_splice_depth_ms()`. Sources: [config fields](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/cliairplay.c#L75-L103), [defaults and parser](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/cliairplay.c#L1968-L2042), [AirPlay 2 client setup](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/cliairplay.c#L1369-L1391).

Practical implication: with this source snapshot, `--latency` is still worth testing, but expect it to affect `warm_lead_ms` / splice queue depth, not the reported `lead_ms=2000` cold-start lead.

### Native AP2 constants that affect latency

Key constants in `src/ap2_client.c`:

- `AP2_FRAMES_PER_CHUNK = 352`, so each packet is about 7.98 ms at 44.1 kHz.
- `AP2_MIN_WARM_LEAD_MS = 250`, the minimum lead for a commanded native AP2 warm start.
- `AP2_CLOCK_LOCK_MS = 2300`, `AP2_CLOCK_SETTLE_MS = 250`, and `AP2_CLOCK_SEAT_EXCHANGES = 3`, used for PTP readiness.
- `AP2_SPLICE_PACING_MS = 600`, the default shallow receiver queue depth for the splice timeline.
- `AP2_PACING_MARGIN_MS = 250` and `AP2_PACING_DEFAULT_BUFFER_MS = 2000`, giving a default pacing window of about 1750 ms when the receiver does not report `latencyMax`.
- `AP2_FILL_MIN_PACKET_GAP_US = 1000`, spacing initial-fill packets about 1 ms apart.

Sources: [native AP2 constants](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_client.c#L58-L144), [splice depth function](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_client.c#L2600-L2627).

Practical implication: the observed ~3 seconds is plausible as roughly fixed AP2 lead (2000 ms) plus splice/capture/pipe overhead. Reducing only `warm_lead_ms` from 600 ms may improve seek/re-anchor responsiveness more than cold live-monitor delay.

### Device latency window and render latency

During native AP2 stream SETUP, cliairplay proposes `latencyMax=88200`, `latencyMin=11025`, `spf=352`, and `sr=<sample_rate>`. At 44.1 kHz, 88200 frames is 2000 ms and 11025 frames is 250 ms. It then parses the receiver's `latencyMin` and `latencyMax` response fields and clamps the effective lead into that window. It also parses `arrivalToRenderLatencyMs` up to 2000 ms but logs it as informational and does not apply it to scheduling. Sources: [stream SETUP fields](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_client.c#L1870-L1883), [render latency and clamp](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_client.c#L1941-L1976), [DESIGN lead status](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/DESIGN.md#L490-L493).

Practical implication: check `[STATUS] latency lead_ms=... device_min_frames=... device_max_frames=... warm_lead_ms=...` every run. If HomePod reports nonzero min/max, it may clamp any attempted lower lead.

### Internal stdin ring

`ap2_session.c` uses a persistent reader thread and a single input ring. The ring capacity is `byte_rate * 4 seconds`, with a 1 MiB floor, and the reader poll slice is 30 ms. This is capacity and flow-control headroom, not evidence that cliairplay intentionally waits four seconds before playback. Sources: [session threading model](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_session.c#L1-L12), [ring constants](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_session.c#L35-L38), [ring sizing](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/src/ap2_session.c#L74-L82).

Practical implication: do not assume the 4-second ring is the measured 3-second latency. Measure `[STATUS] audio buffered_ms` and end-to-end audible delay separately.

### PTP, NTP, and transient/native path

The README describes native AirPlay 2 as HAP transient or pair-verified realtime streaming with PTP or NTP timing, and exposes `--ap2-native`, `--ptp`, `--ptp-shared`, and `--ptp-daemon`. Sources: [route summary](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L21-L31), [multi-room PTP](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L129-L158), [CLI PTP options](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/README.md#L204-L219).

The design document says native AP2 with PTP-timed realtime streaming is the primary path, but buffered type 103 was investigated and removed. It also states buffered cold start was slower than realtime and dominated by initial PTP acquisition. Sources: [DESIGN AP2 path](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/DESIGN.md#L18-L25), [buffered audio removed](https://github.com/music-assistant/airplay-cli/blob/7ebc519884cbb5dd5e15cf92138e68dea00f5a8b/DESIGN.md#L752-L773).

Practical implication: for single HomePod live system audio, PTP is not obviously lower latency than NTP. It may improve group sync, but can add readiness complexity and privilege requirements. Since our successful route is already `timing=ntp`, first reduce capture/pipe and splice settings before forcing PTP.

## Practical test matrix

Record for every test:

- audible delay measured with a click/metronome or video clap test;
- `[STATUS] route`;
- `[STATUS] latency`;
- first `[STATUS] audio buffered_ms`;
- `[STATUS] started requested_unix_ms=... at_unix_ms=...`;
- any `REANCHOR`, `stalled`, starvation, underrun, or reconnect lines.

Suggested order:

| Test | cliairplay flags / cmdpipe strategy | Expected effect | Pass/fail criteria |
| --- | --- | --- | --- |
| Baseline | Current script: `--protocol airplay2 --ap2-native --samplerate 44100 --bitdepth 16 --channels 2`, `START_UNIX_MS=0` | Establish repeatable delay and status values. | HomePod plays cleanly; capture `lead_ms=2000`, `warm_lead_ms=600`. |
| Lower splice depth | Add `--latency 300` | Should lower `warm_lead_ms` if source behavior matches inspected code; may improve warm re-anchor/seek, not necessarily cold live delay. | No dropouts; `[STATUS] latency ... warm_lead_ms=300` or clamp noted. |
| Minimum practical splice | Add `--latency 250` | Tests documented AP2 minimum warm lead. | Accept only if no pops, stalls, or reanchors during 10 minutes. |
| Aggressive splice | Add `--latency 150` | Source comments say 150 ms was measured in flush-ladder tests, but constant keeps 250 ms margin. | Research only; likely reject for MVP if noise/dropouts appear. |
| Higher stability control | Add `--latency 1000` | Confirms whether glitches disappear at higher queue depth. | Use only if 250-300 ms causes instability. |
| Explicit future start avoidance | Ensure script does not set `START_UNIX_MS=now+N`; keep `START_UNIX_MS=0`. | Avoids adding artificial scheduler delay. | `[STATUS] started` should show the true corrected instant, not a large requested future instant. |
| Feed-before-start timing | Start PCM feed before sending `ACTION=START`; compare with START-before-feed. | Should avoid waiting for first packet after START. | First `[STATUS] audio buffered_ms` precedes or closely follows START; no extra startup delay. |
| PTP forced | Add `--ptp` only after baseline; requires UDP 319/320 privilege and network support. | May improve sync, not guaranteed latency reduction. | Compare `clock_ready mode=ptp` readiness and audible delay; reject if startup worsens. |
| PTP shared | Run `cliairplay --ptp-daemon`, then stream with `--ptp --ptp-shared`. | Mostly for multi-room; not first-line for one HomePod. | Accept only if clock is ready reliably and delay improves or sync need exists. |
| RAOP comparison | `--protocol raop` if HomePod accepts it. | RAOP has a 200 ms minimum commanded start floor, but may not be supported/ideal for HomePod. | Compare audio quality, stability, and actual latency; not preferred if native AP2 is reliable. |
| Capture buffer sweep | Keep cliairplay fixed; vary OpenPod capture block size/resampler buffer. | Likely source of latency beyond cliairplay's fixed 2 s lead. | Target sub-100 ms capture-side buffering without underruns. |

## Recommendations

1. First change only runtime flags in the WSL smoke command, starting with `--latency 300`, then `--latency 250`, and inspect whether `warm_lead_ms` changes while `lead_ms` remains 2000.
2. Keep `START_UNIX_MS=0` for live system audio. Do not schedule future starts unless syncing a group.
3. Feed PCM continuously before START or at least ensure the first packet is already buffered; use `[STATUS] audio buffered_ms` as the trigger.
4. Treat the fixed `lead_ms=2000` as the likely floor imposed by this `main` source unless cliairplay is patched or a release behaves differently.
5. After the `--latency` sweep, measure OpenPod's Windows WASAPI capture and WSL bridge buffering separately. The observed ~3 s likely includes cliairplay's 2 s lead plus our capture/pipe path.
6. Do not spend early effort on buffered type 103; the upstream design says it was removed and had no startup win.

#!/usr/bin/env bash
set -euo pipefail

homepod_ip="${1:-192.168.50.237}"
duration_seconds="${2:-20}"
latency_ms="${3:-500}"
root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
backend="${CLIAIRPLAY_BIN:-${root_dir}/work/backend/cliairplay-linux-x86_64}"
cmdpipe="/tmp/openpod-homepod.cmdpipe"
audio_pipe="/tmp/openpod-homepod.pcm"
log_dir="${root_dir}/work/test-runs"
run_id="$(date +%Y%m%d-%H%M%S)"
stdout_log="${log_dir}/homepod-smoke-${run_id}.stdout.log"
stderr_log="${log_dir}/homepod-smoke-${run_id}.stderr.log"

mkdir -p "${log_dir}"
chmod +x "${backend}"
rm -f "${cmdpipe}"
rm -f "${audio_pipe}"
mkfifo "${cmdpipe}"
mkfifo "${audio_pipe}"
exec 3<>"${audio_pipe}"

cleanup() {
  if [[ -n "${backend_pid:-}" ]] && kill -0 "${backend_pid}" 2>/dev/null; then
    {
      echo "ACTION=DISCONNECT"
    } >"${cmdpipe}" 2>/dev/null || true
    sleep 1
    kill "${backend_pid}" 2>/dev/null || true
  fi
  exec 3>&- || true
  rm -f "${cmdpipe}"
  rm -f "${audio_pipe}"
}
trap cleanup EXIT

echo "Starting cliairplay transient AirPlay 2 session to ${homepod_ip}"
echo "Requested AirPlay latency: ${latency_ms} ms"
echo "Backend: ${backend}"
echo "stdout: ${stdout_log}"
echo "stderr: ${stderr_log}"

"${backend}" \
  --protocol airplay2 \
  --ap2-native \
  --port 7000 \
  --latency "${latency_ms}" \
  --dacp openpod-test-001 \
  --cmdpipe "${cmdpipe}" \
  --samplerate 44100 \
  --bitdepth 16 \
  --channels 2 \
  "${homepod_ip}" \
  <"${audio_pipe}" \
  >"${stdout_log}" \
  2>"${stderr_log}" &
backend_pid="$!"

for _ in {1..100}; do
  if grep -q "\\[STATUS\\] connected" "${stderr_log}" "${stdout_log}" 2>/dev/null; then
    break
  fi
  if ! kill -0 "${backend_pid}" 2>/dev/null; then
    echo "Backend exited before connecting"
    cat "${stderr_log}" >&2
    exit 1
  fi
  sleep 0.1
done

if ! grep -q "\\[STATUS\\] connected" "${stderr_log}" "${stdout_log}" 2>/dev/null; then
  echo "Timed out waiting for [STATUS] connected"
  cat "${stderr_log}" >&2
  exit 1
fi

python3 - "${duration_seconds}" >"${audio_pipe}" <<'PY' &
import math
import struct
import sys

duration = float(sys.argv[1])
sample_rate = 44100
frequency = 440.0
amplitude = 0.18
frames = int(duration * sample_rate)

for i in range(frames):
    sample = int(math.sin(2.0 * math.pi * frequency * i / sample_rate) * amplitude * 32767)
    sys.stdout.buffer.write(struct.pack("<hh", sample, sample))
PY
audio_pid="$!"

for _ in {1..100}; do
  if grep -q "\\[STATUS\\] audio buffered_ms=" "${stderr_log}" "${stdout_log}" 2>/dev/null; then
    break
  fi
  if ! kill -0 "${backend_pid}" 2>/dev/null; then
    echo "Backend exited before buffering audio"
    cat "${stderr_log}" >&2
    exit 1
  fi
  sleep 0.1
done

{
  echo "START_UNIX_MS=0"
  echo "ACTION=START"
} >"${cmdpipe}" &
wait "${audio_pid}" || true

sleep 1
echo "Smoke test complete. Check whether the HomePod played a 440 Hz tone."
echo "Recent status lines:"
grep "\\[STATUS\\]" "${stderr_log}" "${stdout_log}" 2>/dev/null | tail -20 || true

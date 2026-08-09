#!/usr/bin/env bash
set -euo pipefail

homepod_ip="${1:-192.168.50.237}"
sample_rate="${2:-44100}"
latency_ms="${3:-300}"
capture_buffer_frames="${4:-default}"
root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
backend="${root_dir}/work/backend/cliairplay-linux-x86_64"
capture_exe="${root_dir}/target/debug/openpod-capture-stdout.exe"
cmdpipe="/tmp/openpod-homepod-raop.cmdpipe"
audio_pipe="/tmp/openpod-homepod-raop.pcm"
log_dir="${root_dir}/work/test-runs"
run_id="$(date +%Y%m%d-%H%M%S)"
stdout_log="${log_dir}/homepod-raop-${run_id}.stdout.log"
stderr_log="${log_dir}/homepod-raop-${run_id}.stderr.log"
capture_log="${log_dir}/homepod-raop-${run_id}.capture.log"

mkdir -p "${log_dir}"
chmod +x "${backend}"

if [[ ! -f "${capture_exe}" ]]; then
  echo "Missing capture binary: ${capture_exe}" >&2
  echo "Build it from Windows PowerShell first:" >&2
  echo "  C:\\Users\\eric7\\.cargo\\bin\\cargo.exe build -p audio-capture --bin openpod-capture-stdout" >&2
  exit 1
fi

rm -f "${cmdpipe}" "${audio_pipe}"
mkfifo "${cmdpipe}" "${audio_pipe}"
exec 3<>"${audio_pipe}"

cleanup() {
  if [[ -n "${capture_pid:-}" ]] && kill -0 "${capture_pid}" 2>/dev/null; then
    kill "${capture_pid}" 2>/dev/null || true
  fi
  if [[ -n "${backend_pid:-}" ]] && kill -0 "${backend_pid}" 2>/dev/null; then
    kill "${backend_pid}" 2>/dev/null || true
  fi
  {
    echo "ACTION=DISCONNECT"
  } >"${cmdpipe}" 2>/dev/null || true
  exec 3>&- || true
  rm -f "${cmdpipe}" "${audio_pipe}"
}
trap cleanup EXIT

echo "Streaming Windows system audio to HomePod using RAOP comparison path"
echo "PCM: ${sample_rate} Hz stereo s16le"
echo "Requested AirPlay latency: ${latency_ms} ms"
echo "Requested capture buffer frames: ${capture_buffer_frames}"
echo "stdout: ${stdout_log}"
echo "stderr: ${stderr_log}"
echo "capture: ${capture_log}"

"${backend}" \
  --protocol raop \
  --port 7000 \
  --latency "${latency_ms}" \
  --cmdpipe "${cmdpipe}" \
  --samplerate "${sample_rate}" \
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

"${capture_exe}" "${sample_rate}" "${capture_buffer_frames}" 2>"${capture_log}" >"${audio_pipe}" &
capture_pid="$!"

for _ in {1..100}; do
  if grep -q "\\[STATUS\\] audio buffered_ms=" "${stderr_log}" "${stdout_log}" 2>/dev/null; then
    break
  fi
  sleep 0.1
done

{
  echo "START_UNIX_MS=0"
  echo "ACTION=START"
} >"${cmdpipe}" &

wait "${backend_pid}"

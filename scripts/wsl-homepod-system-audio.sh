#!/usr/bin/env bash
set -euo pipefail

homepod_ip="${1:-192.168.50.237}"
sample_rate="${2:-44100}"
root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
backend="${root_dir}/work/backend/cliairplay-linux-x86_64"
capture_exe="${root_dir}/target/debug/openpod-capture-stdout.exe"
cmdpipe="/tmp/openpod-homepod.cmdpipe"
log_dir="${root_dir}/work/test-runs"
run_id="$(date +%Y%m%d-%H%M%S)"
stdout_log="${log_dir}/homepod-system-${run_id}.stdout.log"
stderr_log="${log_dir}/homepod-system-${run_id}.stderr.log"
capture_log="${log_dir}/homepod-system-${run_id}.capture.log"

mkdir -p "${log_dir}"
chmod +x "${backend}"

if [[ ! -f "${capture_exe}" ]]; then
  echo "Missing capture binary: ${capture_exe}" >&2
  echo "Build it from Windows PowerShell first:" >&2
  echo "  C:\\Users\\eric7\\.cargo\\bin\\cargo.exe build -p audio-capture --bin openpod-capture-stdout" >&2
  exit 1
fi

rm -f "${cmdpipe}"
mkfifo "${cmdpipe}"

cleanup() {
  {
    echo "ACTION=DISCONNECT"
  } >"${cmdpipe}" 2>/dev/null || true
  rm -f "${cmdpipe}"
}
trap cleanup EXIT

echo "Streaming Windows system audio to HomePod ${homepod_ip}"
echo "Press Ctrl+C to stop."
echo "stdout: ${stdout_log}"
echo "stderr: ${stderr_log}"
echo "capture: ${capture_log}"

{
  sleep 5
  echo "START_UNIX_MS=0"
  echo "ACTION=START"
} >"${cmdpipe}" &

"${capture_exe}" "${sample_rate}" 2>"${capture_log}" | "${backend}" \
  --protocol airplay2 \
  --ap2-native \
  --port 7000 \
  --dacp openpod-test-001 \
  --cmdpipe "${cmdpipe}" \
  --samplerate "${sample_rate}" \
  --bitdepth 16 \
  --channels 2 \
  "${homepod_ip}" \
  >"${stdout_log}" \
  2>"${stderr_log}"

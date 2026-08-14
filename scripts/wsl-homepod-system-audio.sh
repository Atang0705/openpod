#!/usr/bin/env bash
set -euo pipefail

# 中文說明：
# 此腳本在 WSL 內執行，負責把 Windows system audio 串到 HomePod。
# 管線是：
#   openpod-capture-stdout.exe -> FIFO -> patched cliairplay -> HomePod
# Windows GUI/CLI 只負責啟動這個腳本與傳入參數。

homepod_ip="${1:-192.168.50.237}"
sample_rate="${2:-44100}"
latency_ms="${3:-500}"
capture_buffer_frames="${4:-default}"
homepod_port="${OPENPOD_HOMEPOD_PORT:-7000}"
root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
backend="${CLIAIRPLAY_BIN:-${root_dir}/work/backend/cliairplay-linux-x86_64}"
dacp_id="${OPENPOD_DACP_ID:-openpod-test-001}"
capture_exe="${OPENPOD_CAPTURE_EXE:-${root_dir}/bin/openpod-capture-stdout.exe}"
# portable ZIP 使用 bin/openpod-capture-stdout.exe；開發環境則退回 target/debug。
if [[ ! -f "${capture_exe}" && -f "${root_dir}/target/debug/openpod-capture-stdout.exe" ]]; then
  capture_exe="${root_dir}/target/debug/openpod-capture-stdout.exe"
fi
cmdpipe="/tmp/openpod-homepod.cmdpipe"
audio_pipe="/tmp/openpod-homepod-system.pcm"
log_dir="${OPENPOD_LOG_DIR:-${root_dir}/work/logs}"
run_id="$(date +%Y%m%d-%H%M%S)"
stdout_log="${log_dir}/homepod-system-${run_id}.stdout.log"
stderr_log="${log_dir}/homepod-system-${run_id}.stderr.log"
capture_log="${log_dir}/homepod-system-${run_id}.capture.log"

mkdir -p "${log_dir}"
chmod +x "${backend}"

# 缺 capture binary 時直接中止，避免 cliairplay 啟動後沒有音訊輸入。
if [[ ! -f "${capture_exe}" ]]; then
  echo "Missing capture binary: ${capture_exe}" >&2
  echo "Portable builds expect bin/openpod-capture-stdout.exe." >&2
  echo "Development builds can create it with:" >&2
  echo "  C:\\Users\\eric7\\.cargo\\bin\\cargo.exe build -p audio-capture --bin openpod-capture-stdout" >&2
  exit 1
fi

rm -f "${cmdpipe}"
rm -f "${audio_pipe}"
mkfifo "${cmdpipe}"
mkfifo "${audio_pipe}"
exec 3<>"${audio_pipe}"

cleanup() {
  # 結束時停止 capture/backend，送出 DISCONNECT，並清除 FIFO。
  # 這讓 Ctrl+C、GUI Stop、錯誤退出都走同一套清理流程。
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
  rm -f "${cmdpipe}"
  rm -f "${audio_pipe}"
}
trap cleanup EXIT

echo "Streaming Windows system audio to HomePod ${homepod_ip}"
echo "HomePod port: ${homepod_port}"
echo "PCM: ${sample_rate} Hz stereo s16le"
echo "Requested AirPlay latency: ${latency_ms} ms"
echo "Requested capture buffer frames: ${capture_buffer_frames}"
echo "DACP id: ${dacp_id}"
echo "Backend: ${backend}"
echo "Press Ctrl+C to stop."
echo "stdout: ${stdout_log}"
echo "stderr: ${stderr_log}"
echo "capture: ${capture_log}"

"${backend}" \
  --protocol airplay2 \
  --ap2-native \
  --port "${homepod_port}" \
  --latency "${latency_ms}" \
  --dacp "${dacp_id}" \
  --cmdpipe "${cmdpipe}" \
  --samplerate "${sample_rate}" \
  --bitdepth 16 \
  --channels 2 \
  "${homepod_ip}" \
  <"${audio_pipe}" \
  >"${stdout_log}" \
  2>"${stderr_log}" &
backend_pid="$!"

# 等 backend 宣告 connected，再開始餵 Windows system audio。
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

"${capture_exe}" "${sample_rate}" "${capture_buffer_frames}" 2>"${capture_log}" >"${audio_pipe}" &
capture_pid="$!"

# 等 backend 收到第一批音訊並回報 buffered_ms，再送 START。
for _ in {1..100}; do
  if grep -q "\\[STATUS\\] audio buffered_ms=" "${stderr_log}" "${stdout_log}" 2>/dev/null; then
    break
  fi
  if ! kill -0 "${backend_pid}" 2>/dev/null; then
    echo "Backend exited before buffering audio"
    cat "${stderr_log}" >&2
    exit 1
  fi
  if ! kill -0 "${capture_pid}" 2>/dev/null; then
    echo "Capture exited before backend buffered audio"
    cat "${capture_log}" >&2
    exit 1
  fi
  sleep 0.1
done

if ! grep -q "\\[STATUS\\] audio buffered_ms=" "${stderr_log}" "${stdout_log}" 2>/dev/null; then
  echo "Timed out waiting for [STATUS] audio buffered_ms"
  cat "${stderr_log}" >&2
  cat "${capture_log}" >&2
  exit 1
fi

{
  # START_UNIX_MS=0 表示要求 backend 使用最早可行播放時間。
  echo "START_UNIX_MS=0"
  echo "ACTION=START"
} >"${cmdpipe}" &

wait "${backend_pid}"

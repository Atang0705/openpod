#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
desktop_exe="${root_dir}/target/debug/openpod-desktop.exe"
settings_file="${root_dir}/work/openpod-settings.properties"

if [[ ! -f "${desktop_exe}" ]]; then
  echo "Missing desktop app: ${desktop_exe}" >&2
  echo "Build it from Windows PowerShell first:" >&2
  echo "  C:\\Users\\eric7\\.cargo\\bin\\cargo.exe build -p openpod-desktop" >&2
  exit 1
fi

"${desktop_exe}" --config "${settings_file}" "$@"

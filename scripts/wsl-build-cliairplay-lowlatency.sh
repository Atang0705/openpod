#!/usr/bin/env bash
set -euo pipefail

cold_lead_ms="${1:-500}"
warm_lead_ms="${2:-250}"
pacing_buffer_ms="${3:-750}"
ref="${4:-v0.4.12}"

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
src_root="${OPENPOD_WSL_BUILD_ROOT:-${HOME}/.cache/openpod}"
src_dir="${src_root}/airplay-cli-lowlatency-${cold_lead_ms}"
out_dir="${root_dir}/work/backend"
out_bin="${out_dir}/cliairplay-lowlatency-${cold_lead_ms}ms"

mkdir -p "${src_root}" "${out_dir}"

if [[ ! -d "${src_dir}/.git" ]]; then
  git clone --recursive https://github.com/music-assistant/airplay-cli.git "${src_dir}"
fi

cd "${src_dir}"
git fetch --tags --depth 1 origin "${ref}" || true
git checkout "${ref}"
git submodule update --init --recursive

git reset --hard
git clean -xfd

echo "Patching cliairplay:"
echo "  cold lead: ${cold_lead_ms} ms"
echo "  warm lead / splice: ${warm_lead_ms} ms"
echo "  pacing default buffer: ${pacing_buffer_ms} ms"

perl -0pi -e "s/\\.lead_ms = 2000,/.lead_ms = ${cold_lead_ms},/" src/cliairplay.c
perl -0pi -e "s/case 'l': cfg\\.splice_depth_ms = atoi\\(optarg\\); break;/case 'l': cfg.lead_ms = atoi(optarg); cfg.splice_depth_ms = atoi(optarg); break;/" src/cliairplay.c
perl -0pi -e "s/#define AP2_MIN_WARM_LEAD_MS\\s+250/#define AP2_MIN_WARM_LEAD_MS         ${warm_lead_ms}/" src/ap2_client.c
perl -0pi -e "s/#define AP2_SPLICE_PACING_MS\\s+600/#define AP2_SPLICE_PACING_MS         ${warm_lead_ms}/" src/ap2_client.c
perl -0pi -e "s/#define AP2_PACING_DEFAULT_BUFFER_MS\\s+2000/#define AP2_PACING_DEFAULT_BUFFER_MS ${pacing_buffer_ms}/" src/ap2_client.c

if command -v make >/dev/null 2>&1 && command -v gcc >/dev/null 2>&1; then
  make STATIC=1
else
  echo "Missing build tools. Install them in WSL, then rerun:" >&2
  echo "  sudo apt-get update" >&2
  echo "  sudo apt-get install -y build-essential git pkg-config" >&2
  exit 1
fi

candidate="$(find . -type f -name 'cliairplay*' -perm -111 | head -n 1)"
if [[ -z "${candidate}" ]]; then
  echo "Build completed but no cliairplay executable was found" >&2
  exit 1
fi

cp "${candidate}" "${out_bin}"
chmod +x "${out_bin}"

echo "Built ${out_bin}"
"${out_bin}" --check

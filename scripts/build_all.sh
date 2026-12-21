#!/usr/bin/env bash
# Turn-key build on ANY x86-64 Linux (cloud VM / WSL2 / local).
# Needs: ~80 GB free disk, ~16 GB RAM, internet. Run from the repo root:
#   WORK=$HOME/lake-build bash scripts/build_all.sh
# Then the Image is at $WORK/out/Image (+ Image.gz, vmlinux.symvers).
set -euxo pipefail

export WORK="${WORK:-$HOME/lake-build}"
export BAZEL_OUTPUT_ROOT="${BAZEL_OUTPUT_ROOT:-$WORK/bazel}"
export RAM_MB="${RAM_MB:-13000}"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"

# --- deps (Debian/Ubuntu). On other distros install the equivalents. ---
if command -v apt-get >/dev/null; then
  SUDO=""; [ "$(id -u)" -ne 0 ] && SUDO="sudo"   # root sandboxes have no sudo wrapper
  $SUDO apt-get update
  # kleaf host tools (rsync, perl) are REQUIRED — install them non-tolerantly first
  $SUDO apt-get install -y --no-install-recommends rsync perl
  $SUDO apt-get install -y --no-install-recommends \
    git curl python3 python-is-python3 build-essential \
    bc bison flex libssl-dev libelf-dev zip unzip ccache \
    openssl avbtool lz4 cpio || true
fi
# repo launcher
if ! command -v repo >/dev/null; then
  mkdir -p "$HOME/bin"
  curl -sL https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
  chmod +x "$HOME/bin/repo"; export PATH="$HOME/bin:$PATH"
fi

mkdir -p "$WORK" "$BAZEL_OUTPUT_ROOT"
df -h "$WORK"; free -g || true

bash "$HERE/01_setup_source.sh"
bash "$HERE/02_add_sukisu_susfs.sh"
bash "$HERE/03_build.sh"

echo "=== KMI CRC gate ==="
bash "$REPO/gate/gate_kmi_crc.sh" "$WORK/out/vmlinux.symvers" "$REPO/gate/data/pond_required_crcs.tsv" || \
  echo "::gate reported mismatches — review before flashing::"

echo
echo "DONE. Artifacts:"
ls -l "$WORK/out/Image" "$WORK/out/Image.gz" "$WORK/out/vmlinux.symvers" 2>/dev/null || true
echo "Copy $WORK/out/Image.gz back to the Mac; I'll repack it into the stock boot.img."

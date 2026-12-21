#!/usr/bin/env bash
# Build GKI kernel (Bazel/kleaf) and collect artifacts.
set -euxo pipefail

WORK="${WORK:-$HOME/lake-build}"
SRC="$WORK/src"
OUT="$WORK/out"
mkdir -p "$OUT"
cd "$SRC"

# kleaf/Bazel dist build of the arm64 GKI kernel.
# --config=stamp matches the official target; SOURCE_DATE_EPOCH keeps it tidy.
export SOURCE_DATE_EPOCH="$(cd common && git log -1 --pretty=%ct)"

# Keep Bazel's (large) output tree on the big disk too, and cap RAM for a 16 GB runner.
tools/bazel --output_user_root="${BAZEL_OUTPUT_ROOT:-$WORK/bazel}" \
  run --config=stamp \
  --local_ram_resources="${RAM_MB:-13000}" \
  //common:kernel_aarch64_dist -- --dist_dir="$OUT/dist"

echo "== artifacts =="
ls -l "$OUT/dist" || true
# Normalise outputs
cp -f "$OUT/dist/Image" "$OUT/Image"
gzip -n -9 -c "$OUT/Image" > "$OUT/Image.gz"
cp -f "$OUT/dist/vmlinux.symvers" "$OUT/vmlinux.symvers" 2>/dev/null || true

echo "== kernel banner in built Image =="
strings "$OUT/Image" | grep -m1 "Linux version" || true

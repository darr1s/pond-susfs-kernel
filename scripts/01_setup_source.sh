#!/usr/bin/env bash
# Sync Google GKI android15-6.6 source pinned to the tag that matches this device's
# stock kernel (6.6.30-android15-8, commit c338a81f088c, build ab12786305).
set -euxo pipefail

WORK="${WORK:-$HOME/lake-build}"
SRC="$WORK/src"
GKI_TAG="android15-6.6-2024-08_r30"
MANIFEST_BRANCH="common-android15-6.6-2024-08"   # monthly manifest branch the tag belongs to

mkdir -p "$SRC"
cd "$SRC"

# repo launcher
if ! command -v repo >/dev/null; then
  mkdir -p "$HOME/bin"
  curl -sL https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
  chmod +x "$HOME/bin/repo"
  export PATH="$HOME/bin:$PATH"
fi

git config --global user.name  "ci"
git config --global user.email "ci@localhost"
git config --global color.ui false

repo init --depth=1 -u https://android.googlesource.com/kernel/manifest -b "$MANIFEST_BRANCH"

# The monthly branch "android15-6.6-2024-08" was DELETED upstream; only the tag
# "android15-6.6-2024-08_r30" (= this device's kernel, commit c338a81f088c) remains.
# Pin kernel/common to that tag with a local manifest (survives manifest re-sync).
mkdir -p .repo/local_manifests
cat > .repo/local_manifests/pin-common.xml <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <remove-project name="kernel/common" />
  <project path="common" name="kernel/common" remote="aosp" revision="refs/tags/${GKI_TAG}" />
</manifest>
EOF

repo sync -c -j"$(nproc)" --optimized-fetch --fail-fast

cd "$SRC/common"
echo "common HEAD: $(git rev-parse HEAD)"   # expect c338a81f088c4205f15fa790ce3e78fab4c54b6e

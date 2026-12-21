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
repo sync -c -j"$(nproc)" --no-tags --optimized-fetch --fail-fast

# Pin common/ exactly to the device's release tag.
cd "$SRC/common"
git fetch --depth=1 origin "refs/tags/${GKI_TAG}:refs/tags/${GKI_TAG}"
git checkout -f "$GKI_TAG"
echo "common HEAD: $(git rev-parse HEAD)"   # expect c338a81f088c4205f15fa790ce3e78fab4c54b6e

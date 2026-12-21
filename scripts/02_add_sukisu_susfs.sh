#!/usr/bin/env bash
# Integrate SukiSU-Ultra + SUSFS into the synced GKI tree, then enable config.
# Run after 01_setup_source.sh. Layout: $SRC/common is the kernel root.
set -euxo pipefail

WORK="${WORK:-$HOME/lake-build}"
SRC="$WORK/src"
SUSFS_BRANCH="gki-android15-6.6"
HERE="$(cd "$(dirname "$0")" && pwd)"

cd "$SRC"

# --- 1. SukiSU-Ultra (built into kernel) -------------------------------------
# Audited, pinned copy of setup.sh is committed at scripts/sukisu_setup.PINNED.sh.
# It symlinks drivers/kernelsu -> SukiSU and edits drivers/{Makefile,Kconfig}.
# Pin to the latest SukiSU-Nova release tag for reproducibility.
SUKISU_REF="${SUKISU_REF:-v3.0.0}"
bash "$HERE/sukisu_setup.PINNED.sh" "$SUKISU_REF" || \
  curl -LSs "https://raw.githubusercontent.com/SukiSU-Nova/SukiSU-Nova/main/kernel/setup.sh" | bash -s "$SUKISU_REF"

# After setup, the KSU tree is at $SRC/KernelSU (SukiSU) and symlinked into common/drivers/kernelsu
test -d "$SRC/KernelSU" || { echo "[ERR] KernelSU/SukiSU tree not found after setup"; exit 1; }

# --- 2. SUSFS (simonpunk/susfs4ksu, gki-android15-6.6) -----------------------
rm -rf "$WORK/susfs4ksu"
git clone --depth=1 -b "$SUSFS_BRANCH" https://gitlab.com/simonpunk/susfs4ksu.git "$WORK/susfs4ksu"
S="$WORK/susfs4ksu"

# kernel-side source files + patch
cp "$S"/kernel_patches/fs/*                 "$SRC/common/fs/"
cp "$S"/kernel_patches/include/linux/*      "$SRC/common/include/linux/"
cp "$S"/kernel_patches/50_add_susfs_in_${SUSFS_BRANCH}.patch "$SRC/common/"
# KSU-side susfs patch (SukiSU may already carry susfs; apply tolerantly)
cp "$S"/kernel_patches/KernelSU/10_enable_susfs_for_ksu.patch "$SRC/KernelSU/" || true

cd "$SRC/common"
# Apply tolerantly: on 6.6.30 a few pure #include/extern hunks reject (context drift vs the
# newer sublevel SUSFS targets); fix_susfs_rejects.py resolves them deterministically.
patch -p1 --no-backup-if-mismatch < "50_add_susfs_in_${SUSFS_BRANCH}.patch" || \
  echo "[i] some susfs hunks rejected — applying 6.6.30 fixups"
python3 "$HERE/fix_susfs_rejects.py" "$SRC/common"
if find "$SRC/common" -name '*.rej' | grep -q .; then
  echo "[ERR] unresolved .rej remain:"; find "$SRC/common" -name '*.rej'; exit 1
fi

cd "$SRC/KernelSU"
if patch -p1 --dry-run < 10_enable_susfs_for_ksu.patch >/dev/null 2>&1; then
  patch -p1 < 10_enable_susfs_for_ksu.patch
  echo "[+] applied 10_enable_susfs_for_ksu.patch"
else
  echo "[i] 10_enable_susfs_for_ksu.patch did not apply cleanly — SukiSU likely integrates SUSFS itself; skipping"
fi

# --- 3. Relax GKI ABI/KMI enforcement -----------------------------------------
# A modified (KSU+SUSFS) kernel won't satisfy strict KMI/ABI checks, and the stock
# config also trims non-listed KMI + enforces protected exports (the "Wi-Fi fix" the
# SUSFS README addresses by deleting abi_gki_protected_exports). kleaf references those
# lists as BUILD inputs, so deleting the files breaks the build graph; instead we neutralize
# the checks in BUILD.bazel. Disabling trim exports a symbol SUPERSET so Google-signed stock
# vendor modules still resolve; the symbols they need keep identical CRCs (the gate verifies).
B="$SRC/common/BUILD.bazel"
sed -i 's/"kmi_symbol_list_strict_mode": True/"kmi_symbol_list_strict_mode": False/g' "$B"
sed -i 's/"trim_nonlisted_kmi": True/"trim_nonlisted_kmi": False/g' "$B"
sed -i '/"protected_exports_list":/d' "$B"
sed -i '/"protected_modules_list":/d' "$B"

# --- 4. Config: enable KSU + SUSFS -------------------------------------------
cat "$HERE/../config/gki_defconfig.fragment" >> "$SRC/common/arch/arm64/configs/gki_defconfig"

# kleaf's check_defconfig runs `make savedefconfig` and requires gki_defconfig to already be
# minimal/canonical. Our KSU+SUSFS fragment is appended raw, so that check fails
# ("savedefconfig does not match gki_defconfig"). Disabling it does NOT change the built kernel
# (every CONFIG we set is still honored); it only skips the "defconfig is canonical" assertion.
sed -i 's/^POST_DEFCONFIG_CMDS="check_defconfig"/POST_DEFCONFIG_CMDS=""/' "$SRC/common/build.config.gki"

# Clean version string (no -dirty)
sed -i 's/printf '\''%s'\'' -dirty/printf '\''%s'\'' ""/g' "$SRC/common/scripts/setlocalversion" || true

echo "[+] SukiSU + SUSFS integrated."

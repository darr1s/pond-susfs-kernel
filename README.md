# pond-susfs-kernel

Build a **SukiSU-Ultra + SUSFS** GKI kernel for the **Redmi 14C (`pond` / `lake`, MediaTek MT6768)**,
then flash it into the stock `boot.img` on an **unlocked** device.

This exists because KernelSU-family LKM root **cannot** work on the stock kernel: it enforces
`CONFIG_MODULE_SIG_PROTECT`, so an unsigned `kernelsu.ko` is refused at boot. The only way to get
root **with SUSFS** is to compile KSU+SUSFS *into* the kernel and replace `boot.img`.

## Verified device facts (measured on this unit)

| Fact | Value |
|---|---|
| Model / codenames | Redmi 14C `2409BRN2CC`; `ro.product.device=pond`, **bootimage = `lake`** |
| SoC | MediaTek **MT6768** (`ro.board.platform=mt6768`) |
| Android | 15 (SDK 35), build `OS2.0.200.0.VGTTWXM`, patch 2025-08-01 |
| Kernel | `6.6.30-android15-8-gc338a81f088c-ab12786305-4k` (stock Google GKI, **unmodified**) |
| **GKI source tag** | **`android15-6.6-2024-08_r30`** (commit `c338a81f088c` ⇔ build `ab12786305`) |
| Layout | GKI (kernel-only `boot.img`, ramdisk in `init_boot`), **4K pages**, A/B, active slot `_a` |
| Bootloader | **unlocked** (`flash.locked=0`, `verifiedbootstate=orange`) |

The kernel is Google's stock GKI; **all** device-specific code is in closed vendor `.ko` modules
(loaded against the android15-8 KMI). So a correctly-built GKI kernel of this tag loads them — this
is verified by the `gate/` KMI-CRC check against this device's own modules before any flash.

## Build target

- GKI `android15-6.6` @ tag `android15-6.6-2024-08_r30`, `//common:kernel_aarch64_dist` (Bazel/kleaf)
- + **SukiSU-Ultra** (repo `SukiSU-Ultra/SukiSU-Ultra` → now `SukiSU-Nova/SukiSU-Nova`), built **into** vmlinux (`CONFIG_KSU=y`)
- + **SUSFS** (`simonpunk/susfs4ksu` branch `gki-android15-6.6`)
- Wi-Fi fix: delete `common/android/abi_gki_protected_exports_aarch64` (SUSFS README step 11)
- Output artifact: `Image`, `Image.gz`, `vmlinux.symvers`

## How to run (GitHub Actions + Blacksmith free tier)

1. Create a **public** GitHub repo, push this directory.
2. Install the **Blacksmith GitHub App** (blacksmith.sh) on the repo — free tier, no credit card, 3000 min/mo.
3. The workflow uses **`blacksmith-8vcpu-ubuntu-2404`** (32 GB RAM, 160 GB disk) — the 4-vCPU size
   (80 GB disk) is too small for the build's 80-GiB guard.
4. Actions → **Build pond SUSFS kernel** → Run. Download the `kernel-images` artifact when green.

## Then, locally (handled on the Mac over adb/fastboot)

5. `gate/` — the KMI-CRC gate runs **in CI** against this device's module CRCs (committed under
   `gate/data/`) and fails the build on any mismatch, *before* anything is flashable.
6. `local/` — repack the built `Image` into the verified stock `boot.img` and
   `fastboot flash boot` to slot `_a`, boot-test, roll back if needed.

## Rollback (always available, bootloader unlocked)

```
fastboot flash boot <stock boot.img>     # sha256 7f138bddb9f27a75aa357360440d676b9697839e903f30ae69d2b59bcb6e9707
```
Stock images live at `Redmi14C-OS2.0.200.0.VGTTWXM/recovery/stock/` (SHA256SUMS verified).

## Status / iteration notes

Kernel builds usually need 1–2 CI iterations. The two spots most likely to need a tweak:
- **SukiSU ↔ SUSFS interplay**: SukiSU-Ultra bundles its own SUSFS integration; the stock-KernelSU
  `10_enable_susfs_for_ksu.patch` may or may not be needed. `02_add_sukisu_susfs.sh` applies it
  tolerantly and logs the result.
- **Exact Bazel target/flags** for this tag. See `scripts/03_build.sh`.

# Local side (run on the Mac over adb/fastboot) — after CI produces `Image`

CI output: `Image` (+ `Image.gz`, `vmlinux.symvers`). We repack the kernel into **this device's
stock `boot.img`** (keeping its header/cmdline/AVB layout) and flash slot `_a`.

## Inputs
- Built `Image.gz` from the `kernel-images` artifact.
- Stock boot: `Redmi14C-OS2.0.200.0.VGTTWXM/recovery/stock/boot.img`
  (sha256 `7f138bddb9f27a75aa357360440d676b9697839e903f30ae69d2b59bcb6e9707`).

## Repack (kernel-only replacement, boot img v4)
`repack_boot.py STOCK_BOOT IMAGE_OR_GZ OUT.img` replaces only the kernel, keeps ramdisk(0)/header,
and regenerates an **unsigned** AVB footer (valid only on an unlocked/orange device — which this is).
Prefer `avbtool` if installed; otherwise it strips the footer (bootloader tolerates it when unlocked).

## Flash + boot-test (reversible)
```
adb -s UGCIBEYPXKI74XEE reboot bootloader
fastboot getvar current-slot            # expect a
fastboot getvar product                 # expect pond — abort if not
fastboot flash boot OUT.img             # slot _a only
fastboot reboot
```
Then verify:
```
adb wait-for-device
adb shell getprop sys.boot_completed    # 1
adb shell uname -r                      # SukiSU banner; still 6.6.30-android15-8
# Wi-Fi/display sanity, then root:
adb shell su -c id                      # uid=0 (after granting shell in the SukiSU manager)
adb shell 'ls /proc | grep -i susfs'    # SUSFS nodes present
```

## Rollback (anytime)
```
fastboot flash boot /Users/darris/Downloads/Redmi14C-OS2.0.200.0.VGTTWXM/recovery/stock/boot.img
fastboot reboot
```
Slot `_b` still holds stock boot as an extra net; a few failed boots fall back to it.

## If it bootloops / loses Wi-Fi
1. Roll back (above).
2. Read the CI `KMI CRC gate` output — any `MISMATCH` means a module would be rejected (KMI drift);
   rebuild pinned to the exact device sublevel or adjust.
3. If boot is fine but Wi-Fi dead: confirm `abi_gki_protected_exports_aarch64` deletion took effect
   in the build log.

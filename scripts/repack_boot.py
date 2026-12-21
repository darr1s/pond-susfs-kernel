#!/usr/bin/env python3
"""Replace the kernel in an Android boot image v3/v4, keeping header/cmdline/ramdisk.

Usage: repack_boot.py STOCK_BOOT NEW_KERNEL OUT_IMG

For this device (pond / lake GKI): stock boot.img is v4, ramdisk_size=0 (generic ramdisk lives
in init_boot), empty cmdline, gzip-compressed kernel. We swap in the freshly built Image.gz and
zero the v4 boot-signature section (an unlocked/orange-state bootloader boots unsigned images).
Run with: python3 -I repack_boot.py ...
"""
import struct, sys

PAGE = 4096

def pad(b, n=PAGE):
    r = len(b) % n
    return b + (b"\x00" * (n - r) if r else b"")

def main():
    stock_p, kern_p, out_p = sys.argv[1], sys.argv[2], sys.argv[3]
    stock = open(stock_p, "rb").read()
    kernel = open(kern_p, "rb").read()
    if stock[:8] != b"ANDROID!":
        sys.exit("not an Android boot image: " + stock_p)

    ksz_old, rsz, osver, hsz = struct.unpack("<4I", stock[8:24])
    reserved = stock[24:40]
    hv = struct.unpack("<I", stock[40:44])[0]
    if hv not in (3, 4):
        sys.exit(f"only boot img v3/v4 supported here, got v{hv}")
    cmdline = stock[44:44 + 1536]

    # locate ramdisk in the stock image so we can carry it through unchanged
    k_pages = (ksz_old + PAGE - 1) // PAGE
    r_off = PAGE + k_pages * PAGE
    ramdisk = stock[r_off:r_off + rsz]

    hdr = bytearray(hsz if hv == 4 else 1580)
    hdr[0:8] = b"ANDROID!"
    struct.pack_into("<I", hdr, 8, len(kernel))   # new kernel_size
    struct.pack_into("<I", hdr, 12, rsz)          # ramdisk_size unchanged
    struct.pack_into("<I", hdr, 16, osver)
    struct.pack_into("<I", hdr, 20, len(hdr))     # header_size
    hdr[24:40] = reserved
    struct.pack_into("<I", hdr, 40, hv)           # header_version
    hdr[44:44 + 1536] = cmdline
    if hv == 4:
        struct.pack_into("<I", hdr, 1580, 0)      # signature_size = 0 (drop boot signature)

    out = pad(bytes(hdr)) + pad(kernel)
    if rsz:
        out += pad(ramdisk)
    # v4 signature omitted (size 0)

    open(out_p, "wb").write(out)
    print(f"wrote {out_p}: {len(out)} bytes  (kernel {len(kernel)}, ramdisk {rsz}, boot v{hv})")

if __name__ == "__main__":
    main()

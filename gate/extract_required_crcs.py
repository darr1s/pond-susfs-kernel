#!/usr/bin/env python3
"""Extract required symbol CRCs (the __versions / modversions table) from .ko files.

Usage: extract_required_crcs.py OUT.tsv MODULE.ko [MODULE.ko ...]
Output TSV: <symbol>\t<crc_hex>\t<first_module_that_needs_it>
A module that imports symbol S with CRC C will only load if the kernel exports S with CRC C.
Pure-Python ELF64 section reader; no external deps.
"""
import sys, struct

def sections(data):
    assert data[:4] == b'\x7fELF', "not ELF"
    ei_class = data[4]
    if ei_class != 2:  # ELFCLASS64
        return {}
    (e_shoff,) = struct.unpack_from('<Q', data, 0x28)
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from('<HHH', data, 0x3a)
    secs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        sh_name, sh_type = struct.unpack_from('<II', data, off)
        sh_offset, sh_size = struct.unpack_from('<QQ', data, off + 0x18)
        secs.append((sh_name, sh_offset, sh_size))
    # section-header string table
    strtab_off = secs[e_shstrndx][1]
    def name(n):
        end = data.index(b'\0', strtab_off + n)
        return data[strtab_off + n:end].decode('latin1')
    return {name(n): (o, s) for (n, o, s) in secs}

def versions(data):
    secs = sections(data)
    if '__versions' not in secs:
        return []
    off, size = secs['__versions']
    blob = data[off:off + size]
    out = []
    # classic struct modversion_info: unsigned long crc (8B) + char name[56]
    ENTRY = 64
    for i in range(0, len(blob) - ENTRY + 1, ENTRY):
        crc = struct.unpack_from('<Q', blob, i)[0]
        raw = blob[i + 8:i + ENTRY]
        nm = raw.split(b'\0', 1)[0].decode('latin1')
        if nm:
            out.append((nm, crc))
    return out

def main():
    out_path = sys.argv[1]
    req = {}  # symbol -> (crc, module)
    for ko in sys.argv[2:]:
        base = ko.rsplit('/', 1)[-1]
        try:
            d = open(ko, 'rb').read()
        except OSError:
            continue
        for sym, crc in versions(d):
            req.setdefault(sym, (crc, base))
    with open(out_path, 'w') as f:
        for sym in sorted(req):
            crc, mod = req[sym]
            f.write(f"{sym}\t0x{crc:08x}\t{mod}\n")
    print(f"modules scanned: {len(sys.argv) - 2}  unique required symbols: {len(req)} -> {out_path}")

if __name__ == '__main__':
    main()

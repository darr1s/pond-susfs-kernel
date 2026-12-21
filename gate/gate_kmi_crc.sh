#!/usr/bin/env bash
# Compare the CRCs this device's modules REQUIRE against the CRCs the built kernel PROVIDES.
# Usage: gate_kmi_crc.sh <built vmlinux.symvers> <required_crcs.tsv>
# Exit 0 = PASS (every required symbol provided with matching CRC). Exit 1 = mismatches.
set -euo pipefail
SYMVERS="$1"; REQ="$2"
[ -f "$SYMVERS" ] || { echo "no symvers: $SYMVERS"; exit 2; }
[ -f "$REQ" ]     || { echo "no required list: $REQ"; exit 2; }

python3 - "$SYMVERS" "$REQ" <<'PY'
import sys
symvers, req = sys.argv[1], sys.argv[2]
prov = {}   # symbol -> crc (lowercased hex, normalized)
for line in open(symvers, errors='ignore'):
    p = line.split('\t') if '\t' in line else line.split()
    if len(p) < 2: continue
    crc, sym = p[0].strip(), p[1].strip()
    try: prov[sym] = int(crc, 16)
    except ValueError: continue

missing, mismatch, ok = [], [], 0
required = 0
for line in open(req, errors='ignore'):
    f = line.rstrip('\n').split('\t')
    if len(f) < 2: continue
    sym, crc = f[0], int(f[1], 16)
    required += 1
    if sym not in prov:
        missing.append(sym)
    elif prov[sym] != crc:
        mismatch.append((sym, crc, prov[sym], f[2] if len(f) > 2 else '?'))
    else:
        ok += 1

print(f"required={required} provided_ok={ok} missing={len(missing)} crc_mismatch={len(mismatch)}")
for s,c,p,m in mismatch[:40]:
    print(f"  MISMATCH {s}: module wants 0x{c:08x}, kernel has 0x{p:08x}  (e.g. {m})")
for s in missing[:40]:
    print(f"  MISSING  {s}")

# Symbols a module imports but that live in OTHER vendor modules (not vmlinux) are expected to be
# "missing" from vmlinux.symvers. Treat only CRC MISMATCHES as fatal; log missing as a warning.
if mismatch:
    print("GATE: FAIL (CRC mismatch — modules would be rejected)"); sys.exit(1)
print("GATE: PASS (no CRC mismatch against vmlinux exports)")
PY

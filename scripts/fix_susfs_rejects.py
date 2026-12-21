#!/usr/bin/env python3
"""Idempotently apply the few SUSFS hunks that reject on GKI 6.6.30 (android15-6.6-2024-08_r30).

The susfs4ksu gki-android15-6.6 patch is maintained against a newer 6.6 sublevel, so a handful
of pure `#include`/extern additions reject on 6.6.30 due to nearby context drift. Each is a simple
insertion after an anchor line that DOES exist in 6.6.30. Run: fix_susfs_rejects.py <common_dir>
"""
import sys, os

COMMON = sys.argv[1] if len(sys.argv) > 1 else "common"

# (file, anchor_line_endswith, marker_already_present, text_to_insert_after_anchor)
FIXES = [
    ("fs/namespace.c",
     "#include <linux/mnt_idmapping.h>\n",
     "linux/susfs_def.h",
     "#ifdef CONFIG_KSU_SUSFS\n#include <linux/susfs_def.h>\n#endif // #ifdef CONFIG_KSU_SUSFS\n"),
    ("fs/namespace.c",
     "#include <trace/hooks/fs.h>\n",
     "CL_COPY_MNT_NS",
     "#ifdef CONFIG_KSU_SUSFS_SUS_MOUNT\n"
     "extern bool susfs_is_current_ksu_domain(void);\n"
     "extern struct static_key_true susfs_is_sdcard_android_data_not_decrypted;\n\n"
     "#define CL_COPY_MNT_NS BIT(25) /* used by copy_mnt_ns() */\n"
     "#endif // #ifdef CONFIG_KSU_SUSFS_SUS_MOUNT\n"),
    ("fs/proc/base.c",
     "#include <linux/dma-buf.h>\n",
     "linux/susfs_def.h",
     "#if defined(CONFIG_KSU_SUSFS_SUS_MAP) || defined(CONFIG_KSU_SUSFS_OPEN_REDIRECT)\n"
     "#include <linux/susfs_def.h>\n"
     "#endif // #if defined(CONFIG_KSU_SUSFS_SUS_MAP) || defined(CONFIG_KSU_SUSFS_OPEN_REDIRECT)\n"),
    ("mm/memory.c",
     "#include <linux/zswap.h>\n",
     "linux/susfs_def.h",
     "#ifdef CONFIG_KSU_SUSFS_SUS_MAP\n#include <linux/susfs_def.h>\n#endif // #ifdef CONFIG_KSU_SUSFS_SUS_MAP\n"),
]
# task_mmu.c reject is SUS_MAP-only (we don't enable SUS_MAP) -> its #else branch == stock; skip safely.

def apply(path, anchor, marker, text):
    full = os.path.join(COMMON, path)
    with open(full) as f:
        src = f.read()
    if marker in src:
        print(f"  [skip] {path}: marker {marker!r} already present"); return
    if anchor not in src:
        print(f"  [WARN] {path}: anchor not found: {anchor!r}"); return
    src = src.replace(anchor, anchor + text, 1)
    with open(full, "w") as f:
        f.write(src)
    print(f"  [ok]   {path}: inserted after {anchor.strip()!r}")

for args in FIXES:
    apply(*args)

# drop leftover reject files so the build isn't confused
for root, _, files in os.walk(COMMON):
    for fn in files:
        if fn.endswith(".rej") or fn.endswith(".orig"):
            os.remove(os.path.join(root, fn))
print("susfs reject fixup done.")

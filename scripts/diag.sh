#!/usr/bin/env bash
set -u
echo "=== cari version.json ==="
find / -xdev -name "version.json" -not -path "/proc/*" -not -path "/sys/*" 2>/dev/null | head -5
echo "=== cari folder unduh ==="
find / -xdev -type d -name unduh -not -path "/proc/*" 2>/dev/null | head -5
echo "DIAG_SELESAI"

#!/usr/bin/env bash
set -u
echo "== log nginx host =="
ls /var/log/nginx/ 2>/dev/null | head
grep -h "special-ids" /var/log/nginx/*.log 2>/dev/null | tail -15 || echo "tidak ada baris special-ids"
echo "== hit terakhir ke api =="
grep -h "api/v2/" /var/log/nginx/*.log 2>/dev/null | tail -5 || true

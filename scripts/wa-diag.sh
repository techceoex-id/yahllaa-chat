#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== weights+chances+pick =="
docker exec $C sh -lc "sed -n '90,176p' /app/Modules/LuckyCashback/Support/CashbackCurve.php | cut -c1-130" 2>&1

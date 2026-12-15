#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== banner di modul =="
docker exec $C sh -lc "grep -rn \"banner\" /app/Modules/LuckyCashback --include='*.php' | head -12" 2>&1
echo "== payload keys =="
docker exec $C sh -lc "grep -rn \"'round_id'\|'base_win'\|'multiplier'\|'combo' =>\|'sender' =>\" /app/Modules/LuckyCashback/Services/*.php | head -14" 2>&1

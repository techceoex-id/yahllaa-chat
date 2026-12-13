#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_jadwal=$(docker exec "$C" php artisan schedule:list 2>&1 | grep -E "ai:context" | head -2 | tr "\n" "|" | cut -c1-160)"
echo "B_file=$(docker exec "$C" sh -c 'ls -la public/ai-context.json | awk "{print \$5}"')"
echo "C_vip=$(curl -s https://api.yahllaachat.my.id/ai-context.json | python3 -c "import json,sys; d=json.load(sys.stdin); print(len(d['vip']), 'level,', len(d['modules']), 'fitur,', d.get('rooms'))")"
echo "D_tanya:"
curl -sS -m 60 -X POST https://ai.yahllaachat.my.id/api/chat -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"Berapa harga VIP 1 sampai VIP 7? Sebutkan singkat."}]}' | head -c 700
echo
echo "DIAG_SELESAI"

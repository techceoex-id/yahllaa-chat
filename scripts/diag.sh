#!/usr/bin/env bash
set -u
docker cp scripts/ai-patch.js web-ai:/tmp/ai-patch.js >/dev/null 2>&1 || echo "A_cp: gagal"
echo "A_patch=$(docker exec web-ai node /tmp/ai-patch.js 2>&1 | tail -3 | tr "\n" "|" | cut -c1-200)"
docker restart web-ai >/dev/null 2>&1
sleep 6
echo "B_jalan=$(docker logs --tail 3 web-ai 2>&1 | tail -1 | cut -c1-80)"
echo "C_json=$(curl -s -o /dev/null -w "%{http_code}" https://api.yahllaachat.my.id/ai-context.json)"
echo "D_tanya:"
curl -sS -m 60 -X POST https://ai.yahllaachat.my.id/api/chat -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"Berapa harga VIP 5 dan apa saja hak VIP 7? Jawab singkat."}]}' | head -c 800
echo
echo "DIAG_SELESAI"

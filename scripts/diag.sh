#!/usr/bin/env bash
set -u
echo "=== SERVERJS ==="
cat /opt/web-ai/server.js
echo "=== CACHE ==="
grep -E "^CACHE_|^SESSION_DRIVER|^QUEUE_CONNECTION" /opt/src/server/.env 2>/dev/null | head -5
echo "=== LOGO ==="
for f in /opt/src/server/public/unduh/logo.png /opt/src/server/public/unduh/*.png; do [ -f "$f" ] && echo "$f $(md5sum "$f" | cut -d' ' -f1) $(stat -c%s "$f")"; done 2>/dev/null | head -8
echo "=== USER ==="
docker exec appgo-appgo-app-1 php artisan tinker --execute='
$u = \DB::table("users")->where("uid","2087795")->first(["id","name","email","uid"]);
echo "USER=".json_encode($u)."\n";
' 2>&1 | grep "^USER=" | cut -c1-300
echo "DIAG_SELESAI"

#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=/app/app/Http/Controllers/MiniGameWallet2Controller.php
echo "== cfSubmitFlowRun (157-206) =="
docker exec $C sed -n '157,206p' "$F" | cut -c1-180
echo "== throttle pada route mini-game =="
docker exec $C sh -c "grep -rnE 'throttle|RateLimiter|Too many' /app/routes/minigame_wallet.php /app/bootstrap/app.php /app/app/Providers/*.php 2>/dev/null | cut -c1-200 | head -20"
echo "== middleware rute cfRonde/submitFlow =="
docker exec $C php artisan route:list --path=mini-game/crazyfruit --json 2>/dev/null | python3 -c "
import sys,json
try:
  d=json.load(sys.stdin)
except Exception as e:
  print('x',e); raise SystemExit
for r in d[:8]: print(r.get('uri'),'|',r.get('middleware'))"
echo "== log taruhan fruit terakhir =="
docker exec $C sh -c 'tail -5 /app/storage/app/greedy-bets.log 2>/dev/null | cut -c1-200'

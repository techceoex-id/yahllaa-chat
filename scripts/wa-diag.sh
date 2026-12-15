#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== repo getByCategory =="
docker exec $C sh -lc "f=\$(grep -rl 'function getByCategory' /app/Modules/Gifts/Repositories/ 2>/dev/null | head -1); echo \$f; grep -n -A22 'function getByCategory' \$f | head -40"
echo "== controller full v2 =="
docker exec $C sh -lc "sed -n '15,60p' /app/Modules/Gifts/Http/Controllers/Api/GiftController.php"

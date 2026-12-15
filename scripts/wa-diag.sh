#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== flag =="
docker exec -w $D $C php artisan tinker --execute="foreach(['games.launch','gameOpen','places.flags','games'] as \$k){ echo \$k.'='.json_encode(settings()->get(\$k)).PHP_EOL; }" 2>&1 | tail -5
echo "== Places::flag =="
docker exec $C sh -lc "grep -rn 'function flag' /app/app /app/Modules --include='*.php' | head -4 | cut -c1-160" 2>&1

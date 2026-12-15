#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== pemakaian admin_user_id =="
docker exec $C sh -lc "grep -rn 'admin_user_id' /app/Modules/SpecialId | cut -c1-200"
echo "== dedicate saving =="
docker exec $C sh -lc "sed -n '36,56p' /app/Modules/SpecialId/Http/Controllers/Admin/DedicateController.php"
echo "== helper admin lain =="
docker exec $C sh -lc "grep -rn 'Admin::user()' /app/Modules/Mall/Http/Controllers/Admin/*.php 2>/dev/null | head -3 | cut -c1-200"
echo "== grant fungsi =="
docker exec $C sh -lc "grep -n 'function' /app/Modules/SpecialId/Services/SpecialIds.php | head -20"

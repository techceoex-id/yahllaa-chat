#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== modul =="
docker exec $C php artisan module:list 2>/dev/null | grep -E "SpecialId|Mall|Disabled" | head -6
echo "== beri id =="
docker exec $C sh -lc "grep -c 'admin_user_id' /app/Modules/SpecialId/Http/Controllers/Admin/DedicateController.php"
echo "== plate di api =="
docker exec $C sh -lc "grep -c \"'plate' => \\\$plates\" /app/Modules/SpecialId/Http/Controllers/Api/V1/SpecialIdController.php"
echo "== terjemahan =="
docker exec $C sh -lc "grep -c 'ID Cantik' /app/Modules/Mall/Resources/lang/id.json"
echo "== api =="
docker exec $C sh -c 'curl -s -o /dev/null -w "special-ids %{http_code}\n" http://127.0.0.1:8000/api/v2/special-ids'

#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "
import json,sys
rs=json.load(sys.stdin)
hits=[r for r in rs if 'room' in r.get('uri','').lower() and ('GET' in r.get('method',''))]
for r in hits[:12]: print('A_route:', r['method'], r['uri'], '|', (r.get('middleware') or [''])[-1] if r.get('middleware') else '')
" 2>&1 | grep "^A_"
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$v=\Modules\Vip\Services\VipService::active($u);
echo "B_vip_aktif: ".(is_array($v)?("level=".$v["level"]." worn=".$v["is_worn"]):"tidak ada")."\n";
echo "C_switch_warna: ".(\Modules\Vip\Services\VipService::privilegeHas($u,18)?"on":"off")."\n";
echo "D_warna: [".(\Modules\Vip\Services\VipService::privilegeColor($u)??'')."]\n";
echo "E_room_hidup: ".\DB::table("rooms")->where("room_status",1)->count()." total=".\DB::table("rooms")->count()."\n";
' 2>&1 | grep -E "^[B-E]_" | cut -c1-200
echo "DIAG_SELESAI"

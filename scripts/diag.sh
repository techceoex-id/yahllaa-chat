#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_debug=$(docker exec "$C" sh -c 'tail -c 1200 /app/storage/lucky-debug.log 2>/dev/null || echo "tidak ada"' | tr "\n" "|" | cut -c1-700)"
echo "B_mic11=$(docker exec "$C" php artisan tinker --execute='$m=\DB::table("room_microphones")->where("room_id",11)->get(["user_id"]); echo "users=".$m->pluck("user_id")->implode(",")."\n";' 2>&1 | tail -1)"
echo "DIAG_SELESAI"

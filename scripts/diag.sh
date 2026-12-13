#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_ronde=$(docker exec "$C" php artisan tinker --execute='foreach(\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(4)->get(["id","sender_id","receiver_ids","place_id","cost","multiplier","created_at"]) as $r){echo $r->id.":s".$r->sender_id."->".$r->receiver_ids.":room".$r->place_id.":".$r->cost.":x".$r->multiplier.":".substr($r->created_at,11,8)." ";} echo "\n";' 2>&1 | tail -1)"
echo "B_gagal_hari_ini=$(docker exec "$C" php artisan tinker --execute='echo \DB::table("failed_jobs")->where("failed_at",">",now()->startOfDay())->count()."\n";' 2>&1 | tail -1)"
echo "C_log=$(docker exec "$C" sh -c 'grep -h "room_frame.undelivered\|announcement failed" storage/logs/laravel-2026-12-13.log 2>/dev/null | tail -2' | cut -c1-220 | tr "\n" "|")"
echo "DIAG_SELESAI"

#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
L=storage/logs/laravel-2026-12-13.log
echo "A_err=$(docker exec "$C" sh -c "grep -nE 'roomId|SendCustomCommand|pushRoomData' $L | tail -5" | cut -c1-300 | tr "\n" "|")"
echo "B_ekor=$(docker exec "$C" sh -c "grep -nE 'local.ERROR' $L | tail -3" | cut -c1-320 | tr "\n" "|")"
echo "C_room=$(docker exec "$C" php artisan tinker --execute='$r=\DB::table("rooms")->where("id",11)->first(); if(!$r){echo "room 11 tidak ada\n";} else {echo "id=".$r->id." name=".$r->name." mic=".substr((string)$r->microphone,0,30)." updated=".$r->updated_at."\n";}' 2>&1 | tail -1)"
echo "DIAG_SELESAI"

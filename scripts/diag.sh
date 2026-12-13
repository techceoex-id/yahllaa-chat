#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
L=storage/logs/laravel-2026-12-13.log
echo "A_lucky=$(docker exec "$C" sh -c "grep -i 'lucky' $L | tail -6" | cut -c1-260 | tr "\n" "|")"
echo "B_err=$(docker exec "$C" sh -c "grep -iE 'SendCustomCommand|announcement failed' $L | tail -4" | cut -c1-260 | tr "\n" "|")"
echo "C_ronde=$(docker exec "$C" php artisan tinker --execute='$r=\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->first(); if($r){echo "id=".$r->id." sender=".$r->sender_id." recv=".$r->receiver_ids." kind=".$r->place_kind." place=".$r->place_id." cost=".$r->cost." mult=".$r->multiplier." at=".$r->created_at;} echo "\n";' 2>&1 | tail -1)"
echo "DIAG_SELESAI"

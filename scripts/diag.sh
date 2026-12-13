#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_kind=$(docker exec "$C" php artisan tinker --execute='foreach(\DB::table("f_lucky_cashback__rounds")->select("place_kind",\DB::raw("count(*) c"))->groupBy("place_kind")->get() as $r){echo $r->place_kind."=".$r->c." ";} echo "\n";' 2>&1 | tail -1)"
echo "B_akhir=$(docker exec "$C" sh -c 'sed -n "255,300p" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-160' | tr "\n" "|")"
echo "C_pakai=$(docker exec "$C" sh -c 'grep -rn "SendCustomCommand" Modules --include=*.php | head -8 | cut -c1-140' | tr "\n" "|")"
echo "DIAG_SELESAI"

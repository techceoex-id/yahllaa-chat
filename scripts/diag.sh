#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_jobs=$(docker exec "$C" php artisan tinker --execute='echo "jobs=".\DB::table("jobs")->count()." failed=".\DB::table("failed_jobs")->count()."\n"; $f=\DB::table("failed_jobs")->orderByDesc("id")->first(); if($f){echo "terakhir=".substr($f->exception,0,160)."\n";}' 2>&1 | grep -E "^jobs=|^terakhir=" | tr "\n" "|" | cut -c1-400)"
echo "B_ronde=$(docker exec "$C" php artisan tinker --execute='foreach(\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(3)->get(["id","sender_id","receiver_ids","cost","multiplier","created_at"]) as $r){echo $r->id.":".$r->cost.":x".$r->multiplier.":".$r->created_at." ";} echo "\n";' 2>&1 | tail -1)"
echo "DIAG_SELESAI"

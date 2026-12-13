#!/bin/sh
echo "A_antrean=$(php artisan tinker --execute='echo "default=".\Illuminate\Support\Facades\Redis::llen("queues:default")." delayed=".\Illuminate\Support\Facades\Redis::zcard("queues:default:delayed")." reserved=".\Illuminate\Support\Facades\Redis::zcard("queues:default:reserved");' 2>&1 | tail -1)"
echo "B_worker=$(ps aux 2>/dev/null | grep -E "queue:work|horizon|supervisord" | grep -v grep | cut -c1-110 | tr "\n" "|")"
echo "C_lama=$(php artisan tinker --execute='$j=\Illuminate\Support\Facades\Redis::lrange("queues:default",0,2); foreach($j as $x){ $d=json_decode($x,true); echo "JOB=".($d["displayName"]??"?")."\n"; } echo "JUMLAH=".\Illuminate\Support\Facades\Redis::llen("queues:default")."\n";' 2>&1 | grep -E "^JOB=|^JUMLAH=" | tr "\n" " ")"

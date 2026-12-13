#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_gagal=$(docker exec "$C" php artisan tinker --execute='foreach(\DB::table("failed_jobs")->orderByDesc("id")->limit(6)->get(["id","failed_at","queue"]) as $f){echo $f->id."@".$f->failed_at."(".$f->queue.") ";} echo "\n";' 2>&1 | tail -1)"
echo "B_log=$(docker exec "$C" sh -c 'grep -h "room_frame.undelivered" storage/logs/*.log | tail -3' | cut -c1-300 | tr "\n" "|")"
echo "C_ukuran=$(docker exec "$C" php artisan tinker --execute='$r=\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->first(); $p=["sender"=>["id"=>1,"name"=>"x","photo"=>"https://api.yahllaachat.my.id/storage/photo/abcdefgh.jpg"],"receivers"=>[1,21],"cost"=>(int)$r->cost,"multiplier"=>(int)$r->multiplier,"gift_id"=>(int)$r->gift_id,"number"=>(int)$r->number,"combo_id"=>(string)$r->combo_id,"round_id"=>(int)$r->id,"win"=>0]; echo "slim=".strlen(json_encode(["messageContent"=>["message"=>"lucky_cashback_round","senderId"=>"1","round"=>$p]],JSON_UNESCAPED_UNICODE))."\n";' 2>&1 | grep "^slim=" | cut -c1-120)"
echo "DIAG_SELESAI"

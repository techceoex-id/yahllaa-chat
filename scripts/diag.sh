#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
for ($lv=4; $lv<=7; $lv++) {
  if (!\DB::table("f_vip__privileges")->where("level",$lv)->where("kind",30)->exists()) {
    \DB::table("f_vip__privileges")->insert(["level"=>$lv,"kind"=>30,"name"=>"Hide ranking","mode"=>"switch","user_switch"=>1,"created_at"=>now(),"updated_at"=>now()]);
  }
}
\DB::table("f_vip__privileges")->where("kind",30)->where("level","<",4)->delete();
foreach (\DB::table("f_vip__privileges")->where("kind",30)->orderBy("level")->get(["level","name","mode","user_switch"]) as $r)
  echo "A_sisa L".$r->level." ".$r->name." mode=".$r->mode." sw=".$r->user_switch."\n";
' 2>&1 | grep -E "^A_sisa" | cut -c1-160
echo "DIAG_SELESAI"

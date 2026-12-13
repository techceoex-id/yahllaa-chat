#!/bin/sh
TOK=$(php artisan tinker --execute='echo App\Models\User::find(1)->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "TOKLEN=${#TOK}"
for p in /api/profile/get/1 /api/profile/get/21; do
  curl -s -H "Authorization: Bearer $TOK" -H "Accept: application/json" "http://127.0.0.1:8000$p" -o /tmp/r.json
  echo "PATH=$p SIZE=$(wc -c < /tmp/r.json)"
  php -r '$d=json_decode(file_get_contents("/tmp/r.json"),true); $x=$d["data"]??$d; if(isset($x["user"]))$x=$x["user"]; echo "  KEYS=".implode(",",array_slice(array_keys((array)$x),0,30))."\n"; foreach(["colored_name","color_name","has_color_name","frame","vip"] as $k){ $v=array_key_exists($k,(array)$x)?$x[$k]:"TIDAK ADA"; echo "  ".$k."=".(is_array($v)?json_encode($v):(string)$v)."\n"; }'
done
php artisan tinker --execute='DB::table("personal_access_tokens")->where("name","diag")->delete();' >/dev/null 2>&1

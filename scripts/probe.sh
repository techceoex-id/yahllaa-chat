#!/bin/sh
php artisan tinker --execute='
$n=0;
foreach (\Modules\Vip\Models\VipBagItem::where("expires_at",">",now())->get() as $row) {
  $sw = $row->switches; if (is_string($sw)) $sw = json_decode($sw,true) ?: []; $sw = is_array($sw)?$sw:[];
  if (! array_key_exists("18",$sw)) { $sw["18"]=true; $row->switches=$sw; $row->save(); $n++; }
}
echo "SWITCH_DINYALAKAN=".$n."\n";
' 2>&1 | grep "^SWITCH_DINYALAKAN="
TOK=$(php artisan tinker --execute='echo App\Models\User::find(1)->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
for p in /api/profile/get/1 /api/profile/get/21; do
  curl -s -H "Authorization: Bearer $TOK" -H "Accept: application/json" "http://127.0.0.1:8000$p" -o /tmp/r.json
  php -r '$d=json_decode(file_get_contents("/tmp/r.json"),true); $x=$d["data"]??$d; if(isset($x["user"]))$x=$x["user"]; echo "PATH='"$p"' name=".($x["name"]??"")." colored_name=[".($x["colored_name"]??"")."] has_color_name=".var_export($x["has_color_name"]??null,true)."\n";'
done
php artisan tinker --execute='DB::table("personal_access_tokens")->where("name","diag")->delete();' >/dev/null 2>&1

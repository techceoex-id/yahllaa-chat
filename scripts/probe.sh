#!/bin/sh
php artisan tinker --execute='
foreach (\DB::table("users")->whereIn("id",[1,4,21])->get(["id","name","android_version","ios_version","huawei_version","updated_at"]) as $u) { $a=(array)$u; echo "AKUN=".$a["id"]." ".$a["name"]." android=".json_encode($a["android_version"])." ios=".json_encode($a["ios_version"])."\n"; }
' 2>&1 | grep -E "^AKUN=" | cut -c1-220

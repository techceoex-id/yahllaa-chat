#!/bin/sh
php artisan tinker --execute='
$r = \DB::table("rooms")->where("id", 11)->first();
if (! $r) { echo "ROOM11=tidak ada\n"; exit; }
$cols = array_keys((array) $r);
echo "ROOM11=id=".$r->id." name=[".($r->name ?? "")."] uid=".($r->uid ?? "-")." user_id=".($r->user_id ?? "-")." is_open=".($r->is_open ?? "-")." updated=".$r->updated_at."\n";
$owner = \DB::table("users")->where("id", $r->user_id ?? $r->uid ?? 0)->first(["id","name","uid"]);
echo "OWNER=".json_encode($owner)."\n";
echo "KOLOM=".implode(",", array_slice($cols, 0, 25))."\n";
' 2>&1 | grep -E "^ROOM11=|^OWNER=|^KOLOM=" | cut -c1-500

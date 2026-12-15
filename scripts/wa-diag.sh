#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== log special id terakhir ==\n";
foreach (DB::table("special_id_logs")->orderByDesc("id")->limit(10)->get() as $l) {
  echo "id=".$l->id." user=".$l->user_id." ware=".($l->ware_id ?? "-")." aksi=".($l->action ?? "-")." catatan=".substr((string)($l->note ?? ""),0,60)." waktu=".($l->created_at ?? "-")."\n";
}
echo "== wares dijual ==\n";
foreach (DB::table("special_id_wares")->get() as $w) echo "ware=".$w->id." nomor=".$w->value." harga=".$w->price." hari=".$w->days." dijual=".$w->for_sale."\n";
' 2>&1 | tail -16

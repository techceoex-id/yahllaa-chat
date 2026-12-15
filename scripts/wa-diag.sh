#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== gift terakhir ==\n";
foreach (DB::table("f_vip__gift_history")->orderByDesc("id")->limit(5)->get() as $g) {
  echo "id=".$g->id." dari=".$g->sender_id." ke=".$g->receiver_id." lv=".$g->level." hari=".$g->days." harga=".$g->price_coins." waktu=".$g->created_at."\n";
}
echo "== bag penerima ==\n";
foreach (DB::table("f_vip__bag")->orderByDesc("id")->limit(6)->get() as $b) {
  echo "user=".$b->user_id." lv=".$b->level." source=".($b->source ?? "-")." worn=".($b->is_worn ?? 0)." sampai=".($b->expires_at ?? "-")."\n";
}
echo "== item bag vip terakhir ==\n";
foreach (DB::table("f_vip__bag_items")->orderByDesc("id")->limit(6)->get() as $i) {
  echo "user=".$i->user_id." vip_row=".$i->vip_id." lv=".($i->level ?? "-")." kind=".($i->kind ?? "-")." sampai=".($i->expires_at ?? "-")."\n";
}
' 2>&1 | tail -22

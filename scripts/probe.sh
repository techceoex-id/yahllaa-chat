#!/bin/sh
php artisan tinker --execute='
$round = \Modules\LuckyCashback\Models\LuckyCashbackRound::where("multiplier",">",0)->orderByDesc("id")->first();
$svc = app(\Modules\LuckyCashback\Services\LuckyCashbackRoundService::class);
$sender = \App\Models\User::find($round->sender_id);
$payload = $svc->payload($round, $sender);
$content = ["message"=>"lucky_cashback_round","senderId"=>(string)$round->sender_id,"round"=>$payload];
$json = json_encode(["messageContent"=>$content], JSON_UNESCAPED_UNICODE);
echo "UKURAN=".strlen($json)." batas=1024\n";
echo "KUNCI=".implode(",", array_keys($payload))."\n";
foreach ($payload as $k=>$v) { echo "BAGIAN=".$k." ".strlen(json_encode($v, JSON_UNESCAPED_UNICODE))."\n"; }
' 2>&1 | grep -E "^UKURAN=|^KUNCI=|^BAGIAN=" | cut -c1-300

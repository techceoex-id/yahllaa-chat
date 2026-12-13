#!/bin/sh
echo "M_use=$(grep -n "^use .*LuckyCashbackRound;" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | head -2 | tr "\n" " ")"
CLS=$(grep -h "^use .*LuckyCashbackRound;" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | head -1 | sed -E 's/^use //; s/;$//')
echo "M_kelas=$CLS"
php artisan tinker --execute='
$cls = "\\'"$CLS"'";
$round = $cls::where("multiplier",">",0)->orderByDesc("id")->first();
$svc = app(\Modules\LuckyCashback\Services\LuckyCashbackRoundService::class);
$sender = \App\Models\User::find($round->sender_id);
$payload = $svc->payload($round, $sender);
$json = json_encode(["messageContent"=>["message"=>"lucky_cashback_round","senderId"=>(string)$round->sender_id,"round"=>$payload]], JSON_UNESCAPED_UNICODE);
echo "UKURAN=".strlen($json)." batas=1024\n";
foreach ($payload as $k=>$v) { echo "BAGIAN=".$k." ".strlen(json_encode($v, JSON_UNESCAPED_UNICODE))."\n"; }
' 2>&1 | grep -E "^UKURAN=|^BAGIAN=|Error|Exception" | cut -c1-260

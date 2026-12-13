#!/bin/sh
echo "M_model=$(ls Modules/LuckyCashback/Models 2>/dev/null | tr "\n" " ")"
echo "M_ns=$(grep -h "^namespace" Modules/LuckyCashback/Models/*.php 2>/dev/null | head -1)"
php artisan tinker --execute='
$cls = "\\Modules\\LuckyCashback\\Models\\LuckyCashbackRound";
if (! class_exists($cls)) { foreach (get_declared_classes() as $c) { if (str_ends_with($c, "LuckyCashbackRound") && ! str_contains($c,"Event")) { $cls = "\\".$c; break; } } }
echo "KELAS=".$cls."\n";
$round = $cls::where("multiplier",">",0)->orderByDesc("id")->first();
$svc = app(\Modules\LuckyCashback\Services\LuckyCashbackRoundService::class);
$sender = \App\Models\User::find($round->sender_id);
$payload = $svc->payload($round, $sender);
$json = json_encode(["messageContent"=>["message"=>"lucky_cashback_round","senderId"=>(string)$round->sender_id,"round"=>$payload]], JSON_UNESCAPED_UNICODE);
echo "UKURAN=".strlen($json)." batas=1024\n";
foreach ($payload as $k=>$v) { echo "BAGIAN=".$k." ".strlen(json_encode($v, JSON_UNESCAPED_UNICODE))."\n"; }
' 2>&1 | grep -E "^KELAS=|^UKURAN=|^BAGIAN=|Error|Exception" | cut -c1-260

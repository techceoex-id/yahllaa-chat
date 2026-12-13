#!/bin/sh
echo "A_web=$(grep -c minigame_wallet routes/web.php)"
echo "B_rute=$(php artisan route:list 2>/dev/null | grep -ci crazyfruit)"
for u in /crazyfruit/wave/game/cfPola /crazyfruit/wave/game/userInfo /api/crazyfruit/wave/game/cfPola; do
  echo "C_cek=$u -> $(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8000$u")"
done
echo "D_bet=$(grep -n "bet\|minigame_setting\|GameSetting\|option" app/Http/Controllers/MiniGameWallet2Controller.php | head -12 | cut -c1-110 | tr "\n" "|")"
echo "E_tabel=$(php artisan tinker --execute='foreach(\DB::select("show tables") as $t){$n=array_values((array)$t)[0]; if (stripos($n,"game")!==false || stripos($n,"fruit")!==false || stripos($n,"minigame")!==false) echo $n." ";} echo "\n";' 2>&1 | tail -1)"

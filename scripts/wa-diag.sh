#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
F=/app/Modules/LuckyCashback/Support/CashbackCurve.php
echo "== nyalakan VipCenter =="
docker exec -w $D $C php artisan module:enable VipCenter 2>&1 | tail -2
echo "== tambal kurva =="
docker exec $C cat $F > /tmp/cc.php
cp /tmp/cc.php /tmp/cc.bak
python3 - <<'PY3'
f='/tmp/cc.php'
s=open(f).read()
block = ("        $total = array_sum($chances);\n"
         "        $floor = 0.34;\n"
         "        if ($total > 0 && $total < $floor) {\n"
         "            $k = $floor / $total;\n"
         "            foreach ($chances as $m => $c) {\n"
         "                $chances[$m] = $c * $k;\n"
         "            }\n"
         "        }\n")
import re
n,c = re.subn(r"(\n)(\s*)return \$chances;", lambda m: m.group(1)+block+m.group(2)+"return $chances;", s, count=1)
print('PATCHED' if c else 'POLA TIDAK KETEMU')
if c: open(f,'w').write(n)
PY3
docker cp /tmp/cc.php $C:$F
docker exec -w $D $C php -l $F 2>&1 | tail -1
echo "== uji =="
docker exec -w $D $C php artisan tinker --execute="\$c=\Modules\LuckyCashback\Support\LuckyCashbackSettings::curve(); echo json_encode(['sum'=>round(array_sum(\$c->chances()),3),'p5000'=>\$c->pick(5000),'p9000'=>\$c->pick(9000)]);" 2>&1 | tail -2
echo "== cache + reload =="
docker exec -w $D $C php artisan cache:clear 2>&1 | tail -1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -iE "vip|lucky|games" | head -6

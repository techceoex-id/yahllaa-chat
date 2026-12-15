#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
F=/app/Modules/LuckyCashback/Support/CashbackCurve.php
echo "== alias modul =="
docker exec $C sh -lc "grep -o '\"alias\":[^,]*' /app/Modules/LuckyCashback/module.json | head -2"
echo "== backup =="
docker exec $C sh -lc "cp -a $F ${F}.bak-tambal && echo ok"
echo "== tambal =="
docker exec $C python3 - <<'PY2'
import re
f='/app/Modules/LuckyCashback/Support/CashbackCurve.php'
s=open(f).read()
block = ("\n        $total = array_sum($chances);\n"
         "        $floor = 0.34;\n"
         "        if ($total > 0 && $total < $floor) {\n"
         "            $k = $floor / $total;\n"
         "            foreach ($chances as $m => $c) {\n"
         "                $chances[$m] = $c * $k;\n"
         "            }\n"
         "        }\n")
n, c = re.subn(r"\n(\s*)return \$chances;", block + r"\n\1return $chances;", s, count=1)
if c:
    open(f,'w').write(n); print('PATCHED')
else:
    print('POLA TIDAK KETEMU')
PY2
echo "== lint =="
docker exec -w $D $C php -l $F 2>&1 | tail -1
echo "== uji =="
docker exec -w $D $C php artisan tinker --execute="\$c=\Modules\LuckyCashback\Support\LuckyCashbackSettings::curve(); echo json_encode(['sum'=>round(array_sum(\$c->chances()),3),'pick5000'=>\$c->pick(5000),'pick9000'=>\$c->pick(9000)]);" 2>&1 | tail -2
echo "== tanda tangan ulang =="
docker exec -w $D $C sh -lc "FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key php artisan feature:catalogue lucky_cashback --sign-local 2>&1 | tail -3"
docker exec -w $D $C php artisan feature:clear 2>&1 | tail -1
docker exec -w $D $C php artisan feature:cache 2>&1 | tail -1
docker exec -w $D $C php artisan cache:clear 2>&1 | tail -1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -i -E "lucky|disabled" | head -6

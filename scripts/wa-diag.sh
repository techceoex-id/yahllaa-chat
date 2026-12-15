#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
F=/app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php
echo "== backup =="
docker exec $C sh -lc "cp -a $F /tmp/RoomLuckyRegistration.php.bak && echo ok"
echo "== tambal =="
docker exec $C cat $F > /tmp/rl.php
cat > /tmp/patch_rl.py <<'EOF'
p = '/tmp/rl.php'
s = open(p).read()
old = "            json_encode(['messageContent' => $content], JSON_UNESCAPED_UNICODE)\n        );\n    }"
new = ("            json_encode(['messageContent' => $content], JSON_UNESCAPED_UNICODE)\n"
       "        );\n"
       "        // also hand the round to the sender's own phone: the room broadcast does not reach the sender on every stream\n"
       "        try {\n"
       "            \\Modules\\VoiceRooms\\Support\\RoomData::sendToStream_4('SendCustomCommand', $roomId, $senderId, $senderId, json_encode(['messageContent' => $content], JSON_UNESCAPED_UNICODE));\n"
       "        } catch (\\Throwable $e) {\n"
       "        }\n"
       "    }")
if old not in s:
    print('POLA TIDAK KETEMU')
    raise SystemExit(1)
s = s.replace(old, new, 1)
open(p, 'w').write(s)
print('PATCHED')
EOF
python3 /tmp/patch_rl.py || exit 1
docker cp /tmp/rl.php $C:$F
echo "== lint =="
docker exec -w $D $C php -l $F
echo "== sign + reload =="
docker exec -w $D $C sh -lc "FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key php artisan feature:catalogue voice_rooms --sign-local" 2>&1 | tail -3
docker exec -w $D $C php artisan feature:clear 2>&1 | tail -1
docker exec -w $D $C php artisan feature:cache 2>&1 | tail -1
docker exec -w $D $C php artisan cache:clear 2>&1 | tail -1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -E "VoiceRooms|LuckyCashback|VipCenter|Disabled"

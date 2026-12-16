#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
mkdir -p /tmp/sp
printf '%s' 'PD9waHAKCmRlY2xhcmUoc3RyaWN0X3R5cGVzPTEpOwoKbmFtZXNwYWNlIE1vZHVsZXNcU3BlY2lhbElkXFByb3ZpZGVyczsKCnVzZSBJbGx1bWluYXRlXFN1cHBvcnRcU2VydmljZVByb3ZpZGVyOwp1c2UgTW9kdWxlc1xTcGVjaWFsSWRcU2VydmljZXNcU3BlY2lhbElkczsKCmNsYXNzIFNwZWNpYWxJZFNlcnZpY2VQcm92aWRlciBleHRlbmRzIFNlcnZpY2VQcm92aWRlcgp7CiAgICBwdWJsaWMgZnVuY3Rpb24gYm9vdCgpOiB2b2lkCiAgICB7CiAgICAgICAgJHRoaXMtPmxvYWRNaWdyYXRpb25zRnJvbShfX0RJUl9fIC4gJy8uLi9EYXRhYmFzZS9NaWdyYXRpb25zJyk7CiAgICAgICAgJHRoaXMtPmxvYWRUcmFuc2xhdGlvbnNGcm9tKF9fRElSX18gLiAnLy4uL1Jlc291cmNlcy9sYW5nJywgJ2lkX2todXN1cycpOwoKICAgICAgICAvLyBGaXR1ciBsYWluIChWSVAsIGhhZGlhaCwgZXZlbnQpIGJpc2EgbWVtYmVyaSBJRCBraHVzdXMgbGV3YXQgcGFuZ2dpbGFuIGluaS4KICAgICAgICBcQXBwXFN1cHBvcnRcRmVhdHVyZUNhbGxzOjpyZWdpc3RlcigKICAgICAgICAgICAgJ3NwZWNpYWxpZC5naXZlJywKICAgICAgICAgICAgJ3NwZWNpYWxpZCcsCiAgICAgICAgICAgIGZuIChpbnQgJHVzZXJJZCwgaW50ICR3YXJlSWQsID9pbnQgJGRheXMgPSBudWxsLCBzdHJpbmcgJHNvdXJjZSA9ICdmZWF0dXJlJyk6IGJvb2wgPT4gU3BlY2lhbElkczo6Z2l2ZSgkdXNlcklkLCAkd2FyZUlkLCAkZGF5cywgJHNvdXJjZSkKICAgICAgICApOwogICAgICAgIFxBcHBcU3VwcG9ydFxGZWF0dXJlQ2FsbHM6OnJlZ2lzdGVyKAogICAgICAgICAgICAnc3BlY2lhbGlkLmhlbGQnLAogICAgICAgICAgICAnc3BlY2lhbGlkJywKICAgICAgICAgICAgZm4gKGFycmF5ICR1c2VySWRzKTogYXJyYXkgPT4gU3BlY2lhbElkczo6aGVsZCgkdXNlcklkcykKICAgICAgICApOwoKICAgICAgICAvLyBLYXJ0dSB1c2VyIG1lbWJhd2EgSUQga2h1c3VzIHlhbmcgc2VkYW5nIGRpcGFrYWkgKGthbGF1IGFkYSksIHN1cGF5YSBhcHAgYmlzYSBtZW5nZ2FtYmFyIHBpcmluZ2FubnlhLgogICAgICAgIGZvcmVhY2ggKFsndXNlcl92MScsICd1c2VyX3YyJywgJ215X2RhdGEnLCAnc2hvd191c2VyJywgJ3Nob3J0X3VzZXInLCAnZGF0YV91c2VyJ10gYXMgJHBheWxvYWQpIHsKICAgICAgICAgICAgXEFwcFxTdXBwb3J0XFVzZXJQYXlsb2FkOjpleHRlbmQoJHBheWxvYWQsICdzcGVjaWFsaWQnLCBmbiAoXEFwcFxNb2RlbHNcVXNlciAkdXNlcik6IGFycmF5ID0+IFsKICAgICAgICAgICAgICAgICdzcGVjaWFsX2lkJyA9PiBTcGVjaWFsSWRzOjp3b3JuRm9yKChpbnQpICR1c2VyLT5pZCksCiAgICAgICAgICAgIF0pOwogICAgICAgIH0KICAgIH0KCiAgICBwdWJsaWMgZnVuY3Rpb24gcmVnaXN0ZXIoKTogdm9pZAogICAgewogICAgICAgICR0aGlzLT5hcHAtPnNpbmdsZXRvbihTcGVjaWFsSWRzOjpjbGFzcyk7CiAgICB9Cn0K' | base64 -d > /tmp/sp/SpecialIdServiceProvider.php
docker cp /tmp/sp/SpecialIdServiceProvider.php $C:/app/Modules/SpecialId/Providers/SpecialIdServiceProvider.php
docker exec $C php -l /app/Modules/SpecialId/Providers/SpecialIdServiceProvider.php 2>&1 | tail -1
echo "== sign =="
timeout 180 docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key $C php artisan feature:catalogue id_khusus --sign-local --no-interaction 2>&1 | tail -4
timeout 120 docker exec $C php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
sleep 4
echo "== modul =="
docker exec $C sh -c 'php artisan module:list 2>/dev/null | grep -iE "SpecialId|\[Disabled\]" | head -6'
echo "== payload =="
docker exec $C php artisan tinker --execute='$u = App\Models\User::query()->find(1); echo "TOKEN=".$u->createToken("diag")->plainTextToken."\n";' 2>&1 | grep TOKEN= | sed 's/TOKEN=//' > /tmp/tok.txt
T=$(cat /tmp/tok.txt)
for U in "api/users/details?id=1" "api/v1/users/details?id=1" "api/users/1"; do
  code=$(curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" -H "User-Agent: diag" "https://api.yahllaachat.my.id/$U" -o /tmp/p.json -w "%{http_code}")
  echo "-- $U http=$code"
  grep -o "\"special_id\":{[^}]*}[^}]*}[^}]*}[^}]*}[^}]*}" /tmp/p.json | head -1
  grep -o "\"special_id\":[^,]*" /tmp/p.json | head -2
  head -c 160 /tmp/p.json; echo
done
docker exec $C php artisan tinker --execute='App\Models\PersonalAccessToken::query()->where("name","diag")->delete();' >/dev/null 2>&1 || true
echo "== selesai =="

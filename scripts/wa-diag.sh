#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
mkdir -p /tmp/sp
printf '%s' 'PD9waHAKCmRlY2xhcmUoc3RyaWN0X3R5cGVzPTEpOwoKbmFtZXNwYWNlIE1vZHVsZXNcU3BlY2lhbElkXFNlcnZpY2VzOwoKdXNlIEFwcFxDb250cmFjdHNcRGlzcGxheUlkOwp1c2UgQXBwXE1vZGVsc1xVc2VyOwp1c2UgSWxsdW1pbmF0ZVxTdXBwb3J0XEZhY2FkZXNcREI7CgovKioKICogTm9tb3IgeWFuZyBkaXBha2FpIHNlc2VvcmFuZzogSUQga2h1c3VzIHlhbmcgc2VkYW5nIGRpcGFrYWkgKGthbGF1IGFkYSksIGthbGF1IHRpZGFrIHVpZC1ueWEuCiAqIE1vZHVsIGluaSB5YW5nIHRhaHUgSUQga2h1c3VzLCBqYWRpIGRpYWxhaCB5YW5nIG1lbmdpc2kgcG9ydCBEaXNwbGF5SWQgbWlsaWsgYmFzZSBzdXBheWEga290YWsKICogcGVuY2FyaWFuIG1lbmVtdWthbiBvcmFuZyBsZXdhdCBub21vciBJRCBraHVzdXNueWEsIGJ1a2FuIGN1bWEgbGV3YXQgdWlkLgogKi8KY2xhc3MgU3BlY2lhbElkRGlzcGxheUlkIGltcGxlbWVudHMgRGlzcGxheUlkCnsKICAgIHB1YmxpYyBmdW5jdGlvbiBkaXNwbGF5Rm9yKFVzZXIgJHVzZXIpOiBzdHJpbmcKICAgIHsKICAgICAgICAkd29ybiA9IFNwZWNpYWxJZHM6Ondvcm5Gb3IoKGludCkgJHVzZXItPmlkKTsKICAgICAgICAkdmFsdWUgPSBpc19hcnJheSgkd29ybikgPyB0cmltKChzdHJpbmcpICgkd29yblsndmFsdWUnXSA/PyAnJykpIDogJyc7CgogICAgICAgIHJldHVybiAkdmFsdWUgIT09ICcnID8gJHZhbHVlIDogKHN0cmluZykgKCR1c2VyLT51aWQgPz8gJHVzZXItPmlkKTsKICAgIH0KCiAgICBwdWJsaWMgZnVuY3Rpb24gcmVzb2x2ZVNlYXJjaChzdHJpbmcgJHF1ZXJ5KTogP2ludAogICAgewogICAgICAgICRpZHMgPSAkdGhpcy0+dXNlcklkc01hdGNoaW5nKCRxdWVyeSwgJ2V4YWN0Jyk7CgogICAgICAgIHJldHVybiAkaWRzID09PSBbXSA/IG51bGwgOiAoaW50KSAkaWRzWzBdOwogICAgfQoKICAgIHB1YmxpYyBmdW5jdGlvbiB1c2VySWRzTWF0Y2hpbmcoc3RyaW5nICRxdWVyeSwgc3RyaW5nICRtb2RlID0gJ2NvbnRhaW5zJyk6IGFycmF5CiAgICB7CiAgICAgICAgJHZhbHVlID0gdHJpbSgkcXVlcnkpOwogICAgICAgIGlmICgkdmFsdWUgPT09ICcnKSB7CiAgICAgICAgICAgIHJldHVybiBbXTsKICAgICAgICB9CgogICAgICAgICRxID0gREI6OnRhYmxlKCdzcGVjaWFsX2lkX293bmVycyBhcyBvJykKICAgICAgICAgICAgLT5qb2luKCdzcGVjaWFsX2lkX3dhcmVzIGFzIHcnLCAndy5pZCcsICc9JywgJ28ud2FyZV9pZCcpCiAgICAgICAgICAgIC0+d2hlcmUoJ3cuc3RhdHVzJywgMSkKICAgICAgICAgICAgLT53aGVyZSgnby53b3JuJywgMSkKICAgICAgICAgICAgLT53aGVyZShmbiAoJHgpID0+ICR4LT53aGVyZU51bGwoJ28uZXhwaXJlc19hdCcpLT5vcldoZXJlKCdvLmV4cGlyZXNfYXQnLCAnPicsIG5vdygpKSk7CgogICAgICAgIGlmICgkbW9kZSA9PT0gJ2V4YWN0JykgewogICAgICAgICAgICAkcS0+d2hlcmUoJ3cudmFsdWUnLCAkdmFsdWUpOwogICAgICAgIH0gZWxzZWlmICgkbW9kZSA9PT0gJ3N0YXJ0cycpIHsKICAgICAgICAgICAgJHEtPndoZXJlKCd3LnZhbHVlJywgJ2xpa2UnLCAkdmFsdWUgLiAnJScpOwogICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgICRxLT53aGVyZSgndy52YWx1ZScsICdsaWtlJywgJyUnIC4gJHZhbHVlIC4gJyUnKTsKICAgICAgICB9CgogICAgICAgIC8vIHNhdHUgb3JhbmcgYmlzYSBwdW55YSBiZWJlcmFwYSBiYXJpczsgYW1iaWwgeWFuZyB0ZXJiYXJ1IGR1bHUsIHRhbnBhIERJU1RJTkNUIChNeVNRTCBtZW5vbGFrIE9SREVSIEJZIGRpIGx1YXIgU0VMRUNUKQogICAgICAgIHJldHVybiBhcnJheV92YWx1ZXMoYXJyYXlfdW5pcXVlKCRxLT5vcmRlckJ5RGVzYygnby5pZCcpLT5wbHVjaygnby51c2VyX2lkJyktPm1hcChmbiAoJGkpID0+IChpbnQpICRpKS0+YWxsKCkpKTsKICAgIH0KCiAgICBwdWJsaWMgZnVuY3Rpb24gaXNTb2xkTnVtYmVyKHN0cmluZyAkdmFsdWUpOiBib29sCiAgICB7CiAgICAgICAgJHZhbHVlID0gdHJpbSgkdmFsdWUpOwoKICAgICAgICByZXR1cm4gJHZhbHVlICE9PSAnJyAmJiBEQjo6dGFibGUoJ3NwZWNpYWxfaWRfd2FyZXMnKS0+d2hlcmUoJ3ZhbHVlJywgJHZhbHVlKS0+ZXhpc3RzKCk7CiAgICB9Cn0K' | base64 -d > /tmp/sp/SpecialIdDisplayId.php
docker cp /tmp/sp/SpecialIdDisplayId.php $C:/app/Modules/SpecialId/Services/SpecialIdDisplayId.php
docker exec $C php -l /app/Modules/SpecialId/Services/SpecialIdDisplayId.php
docker exec $C php artisan octane:reload >/dev/null 2>&1 || true
sleep 6
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$d = app(App\Contracts\DisplayId::class);
echo "== pasang (worn=1) ==\n";
echo "resolve(100001): "; var_export($d->resolveSearch("100001")); echo "\n";
echo "contains 1000: "; var_export($d->userIdsMatching("1000","contains")); echo "\n";
DB::beginTransaction();
DB::table("special_id_owners")->where("ware_id",3)->update(["worn"=>0]);
echo "== dilepas (worn=0, hanya uji, dikembalikan) ==\n";
echo "resolve(100001): "; var_export($d->resolveSearch("100001")); echo "\n";
DB::rollBack();
echo "== dikembalikan ==\n";
echo "resolve(100001): "; var_export($d->resolveSearch("100001")); echo "\n";
' 2>&1 | grep -v -i warning | tail -9
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(1); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "== API cari keywords=100001 =="
curl -s -m 20 -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/search/users?keywords=100001" | python3 -c "import sys,json; d=json.load(sys.stdin); rows=d.get('data') or []; print('hasil:', len(rows)); [print(' -', r.get('id'), r.get('name'), r.get('special_id',{}).get('value') if isinstance(r.get('special_id'),dict) else None) for r in rows[:3]]" 2>&1 | head -6

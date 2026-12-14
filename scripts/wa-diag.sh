#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
T=$(docker exec "$PHP" sh -lc "grep ^WHATSAPP_TOKEN= /app/.env | cut -d= -f2-" | tr -d '\r\n')
echo "== katalog milik portfolio =="
curl -s -m 25 "https://graph.facebook.com/v21.0/29419693681032779/owned_product_catalogs?access_token=$T" | head -c 300
echo
echo "== katalog terhubung ke WABA =="
curl -s -m 25 "https://graph.facebook.com/v21.0/2381399589371298/product_catalogs?access_token=$T" | head -c 300
echo
echo "== izin token =="
curl -s -m 25 "https://graph.facebook.com/v21.0/me?fields=id,name&access_token=$T" | head -c 120
echo
curl -s -m 25 "https://graph.facebook.com/v21.0/debug_token?input_token=$T&access_token=$T" | python3 -c "import sys,json; d=json.load(sys.stdin).get('data',{}); print('scopes:', ','.join(d.get('scopes',[]))[:400])" 2>/dev/null

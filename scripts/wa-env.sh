#!/usr/bin/env bash
set -u
URL="${WA_ENV_URL:?url kosong}"
C=$(for x in $(docker ps --format '{{.Names}}'); do docker exec "$x" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null && echo "$x" && break; done)
if [ -z "${C:-}" ]; then echo "container php tidak ditemukan"; exit 1; fi
D=$(docker exec "$C" sh -lc 'for d in /var/www/html /app /srv /var/www/*/; do [ -f "$d/artisan" ] && echo "$d" && break; done')
if [ -z "${D:-}" ]; then echo "dir laravel tidak ditemukan"; exit 1; fi
echo "container=$C dir=$D"
curl -fsSL "$URL" -o /tmp/wa.env || { echo "gagal ambil url"; exit 1; }
echo "baris diterima: $(wc -l < /tmp/wa.env)"
docker cp /tmp/wa.env "$C:$D/.env.wa.tmp"
docker exec -e TMP="$D/.env.wa.tmp" -e F="$D/.env" "$C" sh -c '
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in ""|\#*) continue;; esac
  k="${line%%=*}"
  if grep -q "^$k=" "$F"; then sed -i "s|^$k=.*|$line|" "$F"; else printf "%s\n" "$line" >> "$F"; fi
done < "$TMP"
rm -f "$TMP"
grep -c "^WHATSAPP_" "$F"
'
docker exec -w "$D" "$C" php artisan config:clear 2>&1 | tail -2
docker exec -e F="$D/.env" "$C" php -r '
$env=[]; foreach (file(getenv("F")) as $l) { if (preg_match("/^(WHATSAPP_[A-Z_]+)=(.*)$/", trim($l), $m)) { $env[$m[1]]=$m[2]; } }
$t=$env["WHATSAPP_TOKEN"] ?? ""; $p=$env["WHATSAPP_PHONE_NUMBER_ID"] ?? "";
echo "token_len=".strlen($t)." phone_id=".$p."\n";
if ($t==="" || $p==="") { echo "kredensial kosong\n"; exit(1); }
$body=json_encode(["messaging_product"=>"whatsapp","to"=>"6285282656572","type"=>"text","text"=>["body"=>"Tes dari server Yahllaa Chat. Kredensial .env sudah memakai nomor produksi +62 831-8221-1078."]]);
$ctx=stream_context_create(["http"=>["method"=>"POST","header"=>"Authorization: Bearer ".$t."\r\nContent-Type: application/json\r\n","content"=>$body,"ignore_errors"=>true,"timeout"=>25]]);
$r=@file_get_contents("https://graph.facebook.com/v21.0/".$p."/messages", false, $ctx);
echo "hasil: ".substr((string)$r,0,300)."\n";
'

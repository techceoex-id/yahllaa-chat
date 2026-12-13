#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -m1 -E "app")
echo "container=$C"
[ -z "$C" ] && { echo "container tidak ketemu"; docker ps --format '{{.Names}}'; echo "DIAG_SELESAI"; exit 0; }
docker exec "$C" sh -lc 'cd /var/www/html 2>/dev/null || cd /opt/server; pwd; php -v | head -1'
docker exec "$C" sh -lc 'cd /var/www/html 2>/dev/null || cd /opt/server; php artisan tinker --execute="
foreach ([1,21] as \$id) {
  \$u = \App\Models\User::find(\$id);
  if (!\$u) { echo \"user \$id tidak ada\n\"; continue; }
  \$m = \App\Support\UserPayload::extras(null, \"my_data\", \$u);
  \$v = \App\Support\UserPayload::extras(null, \"user_v1\", \$u);
  echo \"uid \$id | my_data colored=\".(\$m[\"colored_name\"] ?? \"-\").\" flag=\".json_encode(\$m[\"has_color_name\"] ?? null).\"\n\";
  echo \"uid \$id | user_v1 colored=\".(\$v[\"colored_name\"] ?? \"-\").\" flag=\".json_encode(\$v[\"has_color_name\"] ?? null).\"\n\";
}
echo \"kunci my_data: \".implode(\",\", array_keys(\App\Support\UserPayload::extras(null, \"my_data\", \App\Models\User::find(1)))).\"\n\";
"' 2>&1 | tail -14
echo "DIAG_SELESAI"

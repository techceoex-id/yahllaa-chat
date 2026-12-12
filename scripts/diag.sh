#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
base64 -d "$(dirname "$0")/anim.b64" > /tmp/anim.webp
docker cp /tmp/anim.webp "$C:/tmp/anim.webp"
docker exec "$C" sh -c 'echo "HASIL ffmpeg di container:"; command -v ffmpeg || echo "ffmpeg tidak ada di container"; ffmpeg -y -v error -i /tmp/anim.webp -frames:v 1 /tmp/o.png 2>&1 | head -4; ls -l /tmp/o.png 2>&1 | head -1; php -r "echo \"shell_exec: \".(function_exists(\"shell_exec\")?\"ada\":\"tidak\").\" disable=\".ini_get(\"disable_functions\").PHP_EOL;"'
echo "DIAG_SELESAI"

#!/usr/bin/env bash
set -u
echo "--- mounts ---"
docker inspect web-ai --format '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{"\n"}}{{end}}' 2>/dev/null | head -10
echo "--- cmd ---"
docker inspect web-ai --format '{{.Config.Cmd}} {{.Config.WorkingDir}}' 2>/dev/null | cut -c1-200
echo "--- files ---"
docker exec web-ai sh -c 'ls -la /app 2>/dev/null | head -20; echo ---; ls /app/public 2>/dev/null | head' 2>&1 | cut -c1-160
echo "--- head html ---"
docker exec web-ai sh -c 'for f in /app/index.html /app/public/index.html /app/views/index.html; do [ -f "$f" ] && echo "FOUND $f" && sed -n "1,40p" "$f"; done' 2>&1 | cut -c1-200 | head -45
echo "DIAG_SELESAI"

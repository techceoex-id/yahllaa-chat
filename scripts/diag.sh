#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "$B64" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | cut -c1-500
echo "DIAG_SELESAI"

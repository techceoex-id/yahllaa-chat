#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfZGFmdGFyPSQocGhwIGFydGlzYW4gcm91dGU6bGlzdCAyPi9kZXYvbnVsbCB8IGdyZXAgLWkgY3JhenlmcnVpdCB8IHNlZCAtRSAncy8gKy8gL2cnIHwgY3V0IC1jMS0xMjAgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkJfbW91bnQ9JChncmVwIC1uICJtaW5pZ2FtZV93YWxsZXQiIC1CNCAtQTIgcm91dGVzL3dlYi5waHAgfCBjdXQgLWMxLTExMCB8IHRyICJcbiIgInwiKSIK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-800
echo "DIAG_SELESAI"

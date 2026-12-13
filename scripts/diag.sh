#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfam9iPSQoY2F0IE1vZHVsZXMvVm9pY2VSb29tcy9Kb2JzL1B1c2hTdHJlYW1EYXRhSm9iLnBocCB8IGdyZXAgLXYgIl5ccyovL1x8XlxzKlwqXHxeXHMqL1wqIiB8IHNlZCAtbiAnMSw3MHAnIHwgY3V0IC1jMS0xMjAgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkJfYW50cmU9JChwaHAgYXJ0aXNhbiB0aW5rZXIgLS1leGVjdXRlPSdlY2hvICJxdWV1ZT0iLmNvbmZpZygicXVldWUuZGVmYXVsdCIpLiIgam9icz0iLlxEQjo6dGFibGUoImpvYnMiKS0+Y291bnQoKS4iIGdhZ2FsX2hhcmlfaW5pPSIuXERCOjp0YWJsZSgiZmFpbGVkX2pvYnMiKS0+d2hlcmUoImZhaWxlZF9hdCIsIj49Iixub3coKS0+c3RhcnRPZkRheSgpKS0+Y291bnQoKTsnIDI+JjEgfCB0YWlsIC0xKSIK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-2200
echo "DIAG_SELESAI"

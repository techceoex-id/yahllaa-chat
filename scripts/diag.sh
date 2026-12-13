#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfYWt0aWY9JChwaHAgYXJ0aXNhbiB0aW5rZXIgLS1leGVjdXRlPSdlY2hvIGdldF9jbGFzcyhhcHAoXE1vZHVsZXNcVm9pY2VSb29tc1xDb250cmFjdHNcU3RyZWFtRW5naW5lOjpjbGFzcykpOycgMj4mMSB8IHRhaWwgLTEpIgplY2hvICJCX2tvZGU9JChncmVwIC1uICJmdW5jdGlvbiBzdHJlYW1TZW5kRGF0YSIgLUE0NSBNb2R1bGVzL1ZvaWNlUm9vbXMvU2VydmljZXMvVXRkU3RyZWFtRW5naW5lLnBocCB8IGN1dCAtYzEtMTMwIHwgdHIgIlxuIiAifCIpIgo=" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-3200
echo "DIAG_SELESAI"

#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfcGF5bG9hZD0kKGdyZXAgLW4gImZ1bmN0aW9uIHBheWxvYWQiIC1BMjggTW9kdWxlcy9MdWNreUNhc2hiYWNrL1NlcnZpY2VzL0x1Y2t5Q2FzaGJhY2tSb3VuZFNlcnZpY2UucGhwIHwgY3V0IC1jMS0xMTAgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkJfdW5kaWFuPSQoZ3JlcCAtcm4gImRyYXduX211bHRpcGxpZXJcfGRyYXdNdWx0aXBsaWVyXHxDYXNoYmFja0N1cnZlIiBNb2R1bGVzL0x1Y2t5Q2FzaGJhY2svU2VydmljZXMvTHVja3lDYXNoYmFja1JvdW5kU2VydmljZS5waHAgfCBoZWFkIC04IHwgY3V0IC1jMS0xMzAgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkNfcHVzaD0kKGdyZXAgLW4gImZ1bmN0aW9uIHB1c2hSb29tRGF0YSIgLUEyMiBNb2R1bGVzL1ZvaWNlUm9vbXMvU3VwcG9ydC9Sb29tRGF0YS5waHAgfCBjdXQgLWMxLTExMCB8IHRyICJcbiIgInwiKSIK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[ABC]_" | cut -c1-1500
echo "DIAG_SELESAI"

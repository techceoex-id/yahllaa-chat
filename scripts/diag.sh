#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfZW5naW5lPSQoZ3JlcCAtcmxuICJmdW5jdGlvbiBzdHJlYW1TZW5kRGF0YSIgTW9kdWxlcyBhcHAgMj4vZGV2L251bGwgfCBoZWFkIC0zIHwgdHIgIlxuIiAiICIpIgpGPSQoZ3JlcCAtcmxuICJmdW5jdGlvbiBzdHJlYW1TZW5kRGF0YSIgTW9kdWxlcyBhcHAgMj4vZGV2L251bGwgfCBoZWFkIC0xKQplY2hvICJCX2tvZGU9JChncmVwIC1uICJmdW5jdGlvbiBzdHJlYW1TZW5kRGF0YSIgLUE0MCAiJEYiIDI+L2Rldi9udWxsIHwgY3V0IC1jMS0xMjUgfCB0ciAiXG4iICJ8IikiCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-2600
echo "DIAG_SELESAI"

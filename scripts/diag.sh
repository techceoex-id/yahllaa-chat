#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfYXdhbD0kKHNlZCAtbiAnMSwzMnAnIE1vZHVsZXMvVm9pY2VSb29tcy9HaWZ0cy9MdWNreS9Sb29tTHVja3lSZWdpc3RyYXRpb24ucGhwIHwgY3V0IC1jMS0xMjAgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkJfcGVtYW5nZ2lsPSQoZ3JlcCAtcm4gImx1Y2t5X2Nhc2hiYWNrLmFubm91bmNlXHxhbm5vdW5jZSIgTW9kdWxlcy9MdWNreUNhc2hiYWNrIDI+L2Rldi9udWxsIHwgaGVhZCAtOCB8IGN1dCAtYzEtMTMwIHwgdHIgIlxuIiAifCIpIgo=" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-1700
echo "DIAG_SELESAI"

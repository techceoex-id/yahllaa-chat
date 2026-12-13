#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfYmVya2FzPSQoZ3JlcCAtcmxuICJsdWNreV9jYXNoYmFja19yb3VuZCIgTW9kdWxlcyBhcHAgMj4vZGV2L251bGwgfCBoZWFkIC01IHwgdHIgIlxuIiAiICIpIgpGPSQoZ3JlcCAtcmxuICJsdWNreV9jYXNoYmFja19yb3VuZCIgTW9kdWxlcyAyPi9kZXYvbnVsbCB8IGhlYWQgLTEpCmVjaG8gIkJfa29kZT0kKGdyZXAgLW4gImx1Y2t5X2Nhc2hiYWNrX3JvdW5kIiAtQjEyIC1BMTggIiRGIiAyPi9kZXYvbnVsbCB8IGN1dCAtYzEtMTMwIHwgdHIgIlxuIiAifCIpIgo=" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-1400
echo "DIAG_SELESAI"

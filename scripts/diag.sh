#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfa29kZT0kKHNlZCAtbiAnMjUwLDMwMHAnIE1vZHVsZXMvTHVja3lDYXNoYmFjay9TZXJ2aWNlcy9MdWNreUNhc2hiYWNrUm91bmRTZXJ2aWNlLnBocCB8IGN1dCAtYzEtMTYwIHwgdHIgIlxuIiAifCIpIgplY2hvICJCX2RhZnRhcj0kKGdyZXAgLXJuICJsdWNreV9jYXNoYmFjay5hbm5vdW5jZSIgTW9kdWxlcyAtLWluY2x1ZGU9Ki5waHAgMj4vZGV2L251bGwgfCBoZWFkIC02IHwgY3V0IC1jMS0xNjAgfCB0ciAiXG4iICJ8IikiCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-2400
echo "DIAG_SELESAI"

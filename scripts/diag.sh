#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfYW5ub3VuY2U9JChncmVwIC1ybiAiYW5ub3VuY2UiIE1vZHVsZXMvTHVja3lDYXNoYmFjayAtLWluY2x1ZGU9Ki5waHAgMj4vZGV2L251bGwgfCBoZWFkIC04IHwgY3V0IC1jMS0xNTAgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkJfcHVzaD0kKGdyZXAgLXJuICJzZW5kVG9TdHJlYW1cfHB1c2hfc3RyZWFtX2RhdGFcfFNlbmRDdXN0b21Db21tYW5kXHxSb29tU3RyZWFtUHVzaCIgTW9kdWxlcy9MdWNreUNhc2hiYWNrIC0taW5jbHVkZT0qLnBocCAyPi9kZXYvbnVsbCB8IGhlYWQgLTggfCBjdXQgLWMxLTE1MCB8IHRyICJcbiIgInwiKSIKZWNobyAiQ19maWxlcz0kKGxzIE1vZHVsZXMvTHVja3lDYXNoYmFjay9TZXJ2aWNlcyAyPi9kZXYvbnVsbCB8IHRyICJcbiIgIiAiKSIK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[ABC]_" | cut -c1-1800
echo "DIAG_SELESAI"

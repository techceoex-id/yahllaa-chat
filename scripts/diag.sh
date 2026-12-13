#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfcGVtYW5nZ2lsPSQoZ3JlcCAtcm4gImFubm91bmNlQ2FzaGJhY2tSb3VuZCIgTW9kdWxlcyBhcHAgMj4vZGV2L251bGwgfCBncmVwIC12ICJwdWJsaWMgc3RhdGljIiB8IGhlYWQgLTQgfCBjdXQgLWMxLTEzMCB8IHRyICJcbiIgInwiKSIKRj0kKGdyZXAgLXJsbiAiYW5ub3VuY2VDYXNoYmFja1JvdW5kIiBNb2R1bGVzIDI+L2Rldi9udWxsIHwgZ3JlcCAtdiBSb29tTHVja3lSZWdpc3RyYXRpb24gfCBoZWFkIC0xKQplY2hvICJCX2Jlcmthcz0kRiIKZWNobyAiQ19wYW5nZ2lsPSQoZ3JlcCAtbiAiYW5ub3VuY2VDYXNoYmFja1JvdW5kIiAtQjE4IC1BNiAiJEYiIDI+L2Rldi9udWxsIHwgY3V0IC1jMS0xNDAgfCB0ciAiXG4iICJ8IikiCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[ABC]_" | cut -c1-1600
echo "DIAG_SELESAI"

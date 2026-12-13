#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfaGl0PSQoZ3JlcCAtcmxuICJsdWNreV9jYXNoYmFja19yb3VuZCIgTW9kdWxlcy9MdWNreUNhc2hiYWNrIDI+L2Rldi9udWxsIHwgaGVhZCAtNSB8IHRyICJcbiIgIiAiKSIKRj0kKGdyZXAgLXJsbiAibHVja3lfY2FzaGJhY2tfcm91bmQiIE1vZHVsZXMvTHVja3lDYXNoYmFjayAyPi9kZXYvbnVsbCB8IGhlYWQgLTEpCmVjaG8gIkJfZmlsZT0kRiIKWyAtbiAiJEYiIF0gJiYgZ3JlcCAtbiAibHVja3lfY2FzaGJhY2tfcm91bmQiIC1COCAtQTE4ICIkRiIgfCBjdXQgLWMxLTE3MCB8IHRyICJcbiIgInwiCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^A_hit=|^B_file=|^[0-9]+[:-]" | cut -c1-2600
echo "DIAG_SELESAI"

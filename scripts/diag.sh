#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfYmVya2FzPSQoZmluZCBwdWJsaWMgcmVzb3VyY2VzL3ZpZXdzIC1pbmFtZSAiKmNyYXp5ZnJ1aXQqIiAyPi9kZXYvbnVsbCB8IGhlYWQgLTggfCB0ciAiXG4iICIgIikiCmVjaG8gIkJfcGVtYW5nZ2lsPSQoZ3JlcCAtcmwgIndhdmUvZ2FtZSIgcHVibGljIHJlc291cmNlcy92aWV3cyAyPi9kZXYvbnVsbCB8IGhlYWQgLTYgfCB0ciAiXG4iICIgIikiCkY9JChncmVwIC1ybCAid2F2ZS9nYW1lIiBwdWJsaWMgcmVzb3VyY2VzL3ZpZXdzIDI+L2Rldi9udWxsIHwgaGVhZCAtMSkKZWNobyAiQ19jb250b2g9JChncmVwIC1vRSAiW1wiJ1xgXVteXCInXGBdKndhdmUvZ2FtZVteXCInXGBdKiIgIiRGIiAyPi9kZXYvbnVsbCB8IGhlYWQgLTYgfCB0ciAiXG4iICJ8IikiCmVjaG8gIkRfdXJsPSQoZ3JlcCAtcmhvRSAiKGh0dHBzPzovL1teXCInXGAgXSp3YXZlL2dhbWVbXlwiJ1xgIF0qKSIgIiRGIiAyPi9kZXYvbnVsbCB8IGhlYWQgLTMgfCB0ciAiXG4iICIgIikiCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[A-D]_" | cut -c1-500
echo "DIAG_SELESAI"

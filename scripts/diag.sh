#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCkY9JChmaW5kIC8gLXBhdGggL3Byb2MgLXBydW5lIC1vIC1uYW1lIFZpcFNlcnZpY2UucGhwIC1wYXRoICIqTW9kdWxlcy9WaXAvKiIgLXByaW50IDI+L2Rldi9udWxsIHwgaGVhZCAtMSkKZWNobyAiRklMRT0kRiIKWyAtbiAiJEYiIF0gJiYgZWNobyAiTUQ1PSQobWQ1c3VtICIkRiIgfCBjdXQgLWQnICcgLWYxKSIKWyAtbiAiJEYiIF0gJiYgZ3JlcCAtbiAiJ29uJyA9PiIgIiRGIiB8IGN1dCAtYzEtMjAwCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^FILE=|^MD5=|^[0-9]+:" | cut -c1-300
echo "DIAG_SELESAI"

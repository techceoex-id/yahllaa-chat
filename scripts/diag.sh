#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfa2lyaW09JChzZWQgLW4gJzE1NSwxODBwJyBNb2R1bGVzL0x1Y2t5Q2FzaGJhY2svU2VydmljZXMvTHVja3lDYXNoYmFja1JvdW5kU2VydmljZS5waHAgfCBjdXQgLWMxLTEzMCB8IHRyICJcbiIgInwiKSIKZWNobyAiQl9pc2k9JChzZWQgLW4gJzI1MCwyOTBwJyBNb2R1bGVzL0x1Y2t5Q2FzaGJhY2svU2VydmljZXMvTHVja3lDYXNoYmFja1JvdW5kU2VydmljZS5waHAgfCBjdXQgLWMxLTEzMCB8IHRyICJcbiIgInwiKSIK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[AB]_" | cut -c1-1700
echo "DIAG_SELESAI"

#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkNBQ0hFPSQoZ3JlcCAtRSAnXkNBQ0hFX1NUT1JFfF5DQUNIRV9EUklWRVInIC9hcHAvLmVudiB8IHRyICdcbicgJyAnKSIKZWNobyAiV09SS0VSUz0kKHBzIGF1eCB8IGdyZXAgLWMgJ1tvXWN0YW5lJykiCmVjaG8gIi0tLSBuZ2lueCBhaSAtLS0iCmdyZXAgLXJuICJhaS55YWhsbGFhY2hhdCIgL2V0Yy9uZ2lueCAyPi9kZXYvbnVsbCB8IGhlYWQgLTUgfCBjdXQgLWMxLTE2MAplY2hvICItLS0ga2FuZGlkYXQgZm9sZGVyIGFpIC0tLSIKbHMgLWQgL3Zhci93d3cvKmFpKiAvYXBwL3B1YmxpYy9haSAvb3B0LyphaSogMj4vZGV2L251bGwKZWNobyAiLS0tIGxvZ28gLS0tIgpmb3IgZiBpbiAvYXBwL3B1YmxpYy91bmR1aC9sb2dvLnBuZyAvdmFyL3d3dy8qL3B1YmxpYy91bmR1aC9sb2dvLnBuZzsgZG8gWyAtZiAiJGYiIF0gJiYgZWNobyAiTE9HTyAkZiAkKG1kNXN1bSAiJGYiIHwgY3V0IC1kJyAnIC1mMSkgJChzdGF0IC1jJXMgIiRmIikiOyBkb25lCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^CACHE=|^WORKERS=|^---|nginx|\.conf|^/|^LOGO " | cut -c1-220
echo "DIAG_SELESAI"

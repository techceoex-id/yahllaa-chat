#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCnBocCBhcnRpc2FuIG9jdGFuZTpyZWxvYWQgPi9kZXYvbnVsbCAyPiYxCmVjaG8gIkFfd2ViPSQoZ3JlcCAtYyBtaW5pZ2FtZV93YWxsZXQgcm91dGVzL3dlYi5waHApIgplY2hvICJCX3J1dGU9JChwaHAgYXJ0aXNhbiByb3V0ZTpsaXN0IDI+L2Rldi9udWxsIHwgZ3JlcCAtY2kgY3JhenlmcnVpdCkiCmZvciB1IGluIC9jcmF6eWZydWl0L3dhdmUvZ2FtZS9jZlBvbGEgL2NyYXp5ZnJ1aXQvd2F2ZS9nYW1lL3VzZXJJbmZvIC9hcGkvY3JhenlmcnVpdC93YXZlL2dhbWUvY2ZQb2xhOyBkbwogIGVjaG8gIkNfY2VrPSR1IC0+ICQoY3VybCAtcyAtbyAvZGV2L251bGwgLXcgIiV7aHR0cF9jb2RlfSIgImh0dHA6Ly8xMjcuMC4wLjE6ODAwMCR1IikiCmRvbmUK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[A-C]_" | cut -c1-300
echo "DIAG_SELESAI"

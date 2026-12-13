#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCnBocCBhcnRpc2FuIG9jdGFuZTpyZWxvYWQgPi9kZXYvbnVsbCAyPiYxCmVjaG8gIkFfYWRhPSQodGVzdCAtZiByb3V0ZXMvbWluaWdhbWVfd2FsbGV0LnBocCAmJiBlY2hvIHlhIHx8IGVjaG8gdGlkYWspIgplY2hvICJCX3J1dGU9JChwaHAgYXJ0aXNhbiByb3V0ZTpsaXN0IDI+L2Rldi9udWxsIHwgZ3JlcCAtY2kgY3JhenlmcnVpdCkiCmZvciB1IGluIC9hcGkvY3JhenlmcnVpdC93YXZlL2dhbWUvY2ZQb2xhIC9hcGkvY3JhenlmcnVpdC93YXZlL2dhbWUvdXNlckluZm87IGRvCiAgZWNobyAiQ19jZWs9JHUgLT4gJChjdXJsIC1zIC1vIC9kZXYvbnVsbCAtdyAiJXtodHRwX2NvZGV9IiAiaHR0cDovLzEyNy4wLjAuMTo4MDAwJHUiKSIKZG9uZQo=" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[A-C]_" | cut -c1-300
echo "DIAG_SELESAI"

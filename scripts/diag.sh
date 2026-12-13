#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCnBocCBhcnRpc2FuIHRpbmtlciAtLWV4ZWN1dGU9Jwokcm93cyA9IFxEQjo6dGFibGUoImZfdmlwX19iYWciKS0+b3JkZXJCeSgidXNlcl9pZCIpLT5vcmRlckJ5KCJsZXZlbCIpLT5saW1pdCg0MCktPmdldChbInVzZXJfaWQiLCJsZXZlbCIsImlzX3dvcm4iLCJzd2l0Y2hlcyJdKTsKZm9yZWFjaCAoJHJvd3MgYXMgJHIpIGVjaG8gIkJBRyB1aWQ9Ii4kci0+dXNlcl9pZC4iIGx2PSIuJHItPmxldmVsLiIgd29ybj0iLiRyLT5pc193b3JuLiIgc3c9Ii5zdWJzdHIoKHN0cmluZykkci0+c3dpdGNoZXMsMCwyNjApLiJcbiI7CmVjaG8gIkNPTFM9Ii5pbXBsb2RlKCIsIiwgXFNjaGVtYTo6Z2V0Q29sdW1uTGlzdGluZygidXNlcnMiKSkuIlxuIjsKJyAyPiYxIHwgZ3JlcCAtRSAiXkJBRyB8XkNPTFM9fEZhdGFsfGVycm9yIiB8IGN1dCAtYzEtNDIwCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | cut -c1-420
echo "DIAG_SELESAI"

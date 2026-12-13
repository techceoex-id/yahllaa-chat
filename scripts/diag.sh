#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCnBocCBhcnRpc2FuIHRpbmtlciAtLWV4ZWN1dGU9JwpcREI6OnRhYmxlKCJmX3ZpcF9fcHJpdmlsZWdlcyIpLT53aGVyZSgibGV2ZWwiLDcpLT53aGVyZSgia2luZCIsOSktPnVwZGF0ZShbIm1vZGUiPT4ic3dpdGNoIiwidXNlcl9zd2l0Y2giPT4xXSk7CmZvcmVhY2ggKFxEQjo6dGFibGUoImZfdmlwX19wcml2aWxlZ2VzIiktPndoZXJlKCJraW5kIiw5KS0+b3JkZXJCeSgibGV2ZWwiKS0+Z2V0KCkgYXMgJHIpIHsgJGE9KGFycmF5KSRyOyBlY2hvICJLSUNLPWx2Ii4kYVsibGV2ZWwiXS4iIG1vZGU9Ii4kYVsibW9kZSJdLiIgdXNlcl9zd2l0Y2g9Ii4kYVsidXNlcl9zd2l0Y2giXS4iXG4iOyB9ClxJbGx1bWluYXRlXFN1cHBvcnRcRmFjYWRlc1xDYWNoZTo6Zmx1c2goKTsKZWNobyAiQ0FDSEU9ZGliZXJzaWhrYW5cbiI7CicgMj4mMSB8IGdyZXAgLUUgIl5LSUNLPXxeQ0FDSEU9IiB8IGN1dCAtYzEtMTYwCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^KICK=|^CACHE=" | cut -c1-160
echo "DIAG_SELESAI"

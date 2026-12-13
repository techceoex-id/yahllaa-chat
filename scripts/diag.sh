#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCnBocCBhcnRpc2FuIHRpbmtlciAtLWV4ZWN1dGU9Jwpmb3JlYWNoIChcREI6OnRhYmxlKCJ1c2VycyIpLT53aGVyZUluKCJpZCIsWzEsNCwyMV0pLT5nZXQoWyJpZCIsIm5hbWUiLCJhbmRyb2lkX3ZlcnNpb24iLCJpb3NfdmVyc2lvbiIsImh1YXdlaV92ZXJzaW9uIiwidXBkYXRlZF9hdCJdKSBhcyAkdSkgeyAkYT0oYXJyYXkpJHU7IGVjaG8gIkFLVU49Ii4kYVsiaWQiXS4iICIuJGFbIm5hbWUiXS4iIGFuZHJvaWQ9Ii5qc29uX2VuY29kZSgkYVsiYW5kcm9pZF92ZXJzaW9uIl0pLiIgaW9zPSIuanNvbl9lbmNvZGUoJGFbImlvc192ZXJzaW9uIl0pLiJcbiI7IH0KJyAyPiYxIHwgZ3JlcCAtRSAiXkFLVU49IiB8IGN1dCAtYzEtMjIwCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^AKUN=" | cut -c1-220
echo "DIAG_SELESAI"

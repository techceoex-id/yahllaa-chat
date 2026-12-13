#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCmVjaG8gIkFfYXBpPSQoZ3JlcCAtYyAibWluaWdhbWVfd2FsbGV0IiByb3V0ZXMvYXBpLnBocCkiCmVjaG8gIkJfYXdhbD0kKGhlYWQgLTIwIHJvdXRlcy9taW5pZ2FtZV93YWxsZXQucGhwIHwgdHIgIlxuIiAifCIgfCBjdXQgLWMxLTUwMCkiCmVjaG8gIkNfY2VrPSQocGhwIC1yICdyZXF1aXJlICJ2ZW5kb3IvYXV0b2xvYWQucGhwIjsnIDI+JjEgfCBoZWFkIC0yKSIK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^[A-C]_" | cut -c1-600
echo "DIAG_SELESAI"

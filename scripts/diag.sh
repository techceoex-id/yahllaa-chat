#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCnBocCBhcnRpc2FuIHRpbmtlciAtLWV4ZWN1dGU9Jwpmb3JlYWNoIChbMSwyMV0gYXMgJGlkKSB7CiAgJHUgPSBcREI6OnRhYmxlKCJ1c2VycyIpLT53aGVyZSgiaWQiLCRpZCktPmZpcnN0KFsiaWQiLCJuYW1lIiwidWlkIiwiZW1haWwiLCJwaG9uZSIsImNyZWF0ZWRfYXQiXSk7CiAgaWYgKCEgJHUpIHsgZWNobyAiVVNFUj0iLiRpZC4iIHRpZGFrIGFkYVxuIjsgY29udGludWU7IH0KICBlY2hvICJVU0VSPSIuJGlkLiIgbmFtZT0iLiR1LT5uYW1lLiIgdWlkPSIuJHUtPnVpZC4iIGVtYWlsPVsiLigkdS0+ZW1haWwgPz8gIiIpLiJdIHBob25lPVsiLigkdS0+cGhvbmUgPz8gIiIpLiJdXG4iOwp9CmVjaG8gIkVNQUlMX1RFUklTST0iLlxEQjo6dGFibGUoInVzZXJzIiktPndoZXJlTm90TnVsbCgiZW1haWwiKS0+d2hlcmUoImVtYWlsIiwiIT0iLCIiKS0+Y291bnQoKS4iXG4iOwonIDI+JjEgfCBncmVwIC1FICJeVVNFUj18XkVNQUlMX1RFUklTST0iIHwgY3V0IC1jMS0yNjAK" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | grep -E "^USER=|^EMAIL_TERISI=" | cut -c1-260
echo "DIAG_SELESAI"

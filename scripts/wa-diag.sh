#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=$(docker exec $C sh -c 'find /app -name "MiniGameWallet2Controller.php" -not -path "*/vendor/*" | head -1')
echo "file: $F"
docker exec $C wc -l "$F"
docker exec $C sh -c "grep -nE 'function |max|limit|min|throw|response\\(\\)->json|error|gagal|settle|credit|increment|balance' '$F' | cut -c1-170 | head -90"

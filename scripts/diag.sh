#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_dir=$(docker exec "$C" sh -c 'ls public/games 2>/dev/null | head -20 | tr "\n" " "')"
echo "B_cari=$(docker exec "$C" sh -c 'grep -rl "not Found" public --include=*.js --include=*.html 2>/dev/null | head -6 | tr "\n" " "')"
echo "C_rute=$(docker exec "$C" sh -c 'grep -rn "fruit\|crazy" routes/*.php Modules/*/Routes/*.php 2>/dev/null | head -8 | cut -c1-130' | tr "\n" "|")"
echo "DIAG_SELESAI"

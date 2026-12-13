#!/usr/bin/env bash
set -u
echo "A_cfgfile=$(docker exec appgo-caddy-1 sh -c 'grep -rl "ai.yahllaachat" /etc/caddy 2>/dev/null | tr "\n" " "')"
docker exec appgo-caddy-1 sh -c 'grep -B2 -A10 "ai.yahllaachat" /etc/caddy/Caddyfile 2>/dev/null | head -30' | sed 's/^/B_cfg: /'
echo "C_docker=$(docker ps --format "{{.Names}}|{{.Image}}" | tr "\n" " ")"
echo "D_cari=$(grep -rl "asisten resmi aplikasi Yahllaa" /opt /root /srv 2>/dev/null | head -5 | tr "\n" " ")"
echo "E_pm2=$(ls /opt 2>/dev/null | tr "\n" " ")"
echo "DIAG_SELESAI"

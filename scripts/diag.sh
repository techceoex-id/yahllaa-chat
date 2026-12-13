#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_strip_di_server=$(docker exec "$C" sh -c 'grep -c "function strip" /app/Modules/Vip/Services/VipService.php')"
echo "B_hook_model=$(docker exec "$C" sh -c 'grep -c "booted" /app/Modules/Vip/Models/VipBagItem.php')"
echo "C_sintaks_vipservice=$(docker exec "$C" php -l Modules/Vip/Services/VipService.php 2>&1 | tail -1)"
echo "D_sintaks_model=$(docker exec "$C" php -l Modules/Vip/Models/VipBagItem.php 2>&1 | tail -1)"
echo "DIAG_SELESAI"

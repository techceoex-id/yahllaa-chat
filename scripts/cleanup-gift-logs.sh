#!/usr/bin/env bash
# Hapus baris gift_logs yang lebih tua dari N hari (default 30) agar disk tidak penuh.
# Usage: bash scripts/cleanup-gift-logs.sh [days]
set -euo pipefail

DAYS="${1:-${GIFT_LOG_RETENTION_DAYS:-30}}"
CONTAINER="${MYSQL_CONTAINER:-appgo-mysql-1}"
DB="${MYSQL_DATABASE:-app_go}"
CHUNK="${CHUNK:-5000}"

if ! docker inspect "$CONTAINER" >/dev/null 2>&1; then
  echo "Container $CONTAINER tidak ditemukan" >&2
  exit 1
fi

echo "Memangkas gift_logs lebih tua dari ${DAYS} hari (batch ${CHUNK})..."

while true; do
  deleted="$(docker exec "$CONTAINER" sh -c "mysql -uroot -p\"\$MYSQL_ROOT_PASSWORD\" -N -B \"$DB\" -e \"DELETE FROM gift_logs WHERE created_at < DATE_SUB(NOW(), INTERVAL $DAYS DAY) ORDER BY id LIMIT $CHUNK; SELECT ROW_COUNT();\"" 2>/dev/null | tail -n 1 | tr -dc '0-9')"
  deleted="${deleted:-0}"
  echo "  dihapus batch: $deleted"
  [ "$deleted" = "0" ] && break
  sleep 0.2
done

echo "Selesai."

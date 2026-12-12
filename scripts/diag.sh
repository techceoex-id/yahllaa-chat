#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'which ffmpeg dwebp webpmux convert magick 2>/dev/null | tr "\n" " "; echo; echo "HASIL alat:"; for t in ffmpeg dwebp webpmux anim_dump convert python3; do printf "%s: " $t; (command -v $t >/dev/null && echo ada) || echo tidak; done; echo "gd webp: $(php -r "echo json_encode(gd_info()[\"WebP Support\"] ?? null);")"; f=$(find /app/storage -name "frame_*.webp" 2>/dev/null | head -1); echo "contoh webp: ${f:-tidak ada}"; if [ -n "$f" ]; then head -c 48 "$f" | xxd | head -3; php -r "var_dump(@imagecreatefromstring(file_get_contents(\"$f\")) !== false);"; fi'
echo "DIAG_SELESAI"

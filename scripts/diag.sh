#!/usr/bin/env bash
set -u
echo "A_err=$(docker exec web-ai node /tmp/ai-patch.js 2>&1 | head -8 | tr '\n' '|' | cut -c1-400)"
echo "B_awal=$(docker exec web-ai sh -c 'head -c 120 /tmp/ai-patch.js' | tr '\n' ' ')"
echo "DIAG_SELESAI"

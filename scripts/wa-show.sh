#!/usr/bin/env bash
set -u
sed -E 's/(AIza[0-9A-Za-z_-]{10,}|gsk_[A-Za-z0-9]{10,}|sk-[A-Za-z0-9_-]{10,}|csk-[A-Za-z0-9]{10,}|eyJ[A-Za-z0-9._-]{20,}|[A-Za-z0-9_-]{40,})/***MASK***/g' /opt/web-ai/server.js
echo "== env dir =="
ls -la /opt/web-ai/ | head -20

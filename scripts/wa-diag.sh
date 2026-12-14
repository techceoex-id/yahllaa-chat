#!/usr/bin/env bash
set -u
M='s/(AIza[0-9A-Za-z_-]{10,}|sk-[A-Za-z0-9_-]{10,}|eyJ[A-Za-z0-9._-]{20,}|[A-Za-z0-9_-]{40,})/***/g'
echo "== dir =="; ls -la /opt/web-ai 2>/dev/null | head -15
echo "== lines =="; wc -l /opt/web-ai/server.js 2>/dev/null
echo "== proc =="; ps aux | grep -E "web-ai|node " | grep -v grep | head -8
echo "== ports =="; (ss -lntp 2>/dev/null || netstat -lntp 2>/dev/null) | head -20
echo "== envnames =="; grep -oE "process\.env\.[A-Z0-9_]+" /opt/web-ai/server.js 2>/dev/null | sort -u | head -20
echo "== routes =="; grep -nE "app\.(get|post|use)\(|listen\(" /opt/web-ai/server.js 2>/dev/null | sed -E "$M" | head -25
echo "== chat =="; grep -nE "api/chat" -A 25 /opt/web-ai/server.js 2>/dev/null | sed -E "$M" | head -45
echo "== model =="; grep -noE "gemini[0-9a-zA-Z._-]*|gpt-[0-9a-zA-Z._-]+|claude[0-9a-zA-Z._-]+|generativelanguage[^\"']*|api\.openai\.com[^\"']*" /opt/web-ai/server.js 2>/dev/null | sort -u | head -12

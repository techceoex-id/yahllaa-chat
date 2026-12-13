#!/bin/sh
echo "A_engine=$(grep -rln "function streamSendData" Modules app 2>/dev/null | head -3 | tr "\n" " ")"
F=$(grep -rln "function streamSendData" Modules app 2>/dev/null | head -1)
echo "B_kode=$(grep -n "function streamSendData" -A40 "$F" 2>/dev/null | cut -c1-125 | tr "\n" "|")"

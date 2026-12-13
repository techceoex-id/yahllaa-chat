#!/usr/bin/env bash
set -u
echo "A_log=$(docker logs --tail 40 web-ai 2>&1 | grep -iE "data:|gagal|LLM" | tail -3 | tr "\n" "|" | cut -c1-300)"
echo "B_ctx_dalam=$(docker exec web-ai node -e "fetch('https://api.yahllaachat.my.id/ai-context.json').then(r=>r.text()).then(t=>console.log('len='+t.length+' head='+t.slice(0,60))).catch(e=>console.log('ERR '+e.message))" 2>&1 | tail -2 | tr "\n" " " | cut -c1-250)"
echo "C_build=$(docker exec web-ai node -e "const s=require('fs').readFileSync('/app/server.js','utf8'); console.log('CTX='+/AI_CONTEXT\|\|'([^']*)'/.exec(s)[1]); console.log('vip='+(s.indexOf('VIP (harga dalam koin')>-1));" 2>&1 | tail -2 | tr "\n" " ")"
echo "D_env=$(docker exec web-ai sh -c 'printenv | grep -c AI_CONTEXT')"
echo "DIAG_SELESAI"

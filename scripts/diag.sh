#!/usr/bin/env bash
set -u
cat > /tmp/ai-patch.js <<'JS'
const fs = require('fs');
const p = '/app/server.js';
let s = fs.readFileSync(p, 'utf8');
let n = 0;
const a = "process.env.AI_CONTEXT||''";
if (s.includes(a)) { s = s.replace(a, "process.env.AI_CONTEXT||'https://api.yahllaachat.my.id/ai-context.json'"); n++; }
const anchor = " if(d.modules&&d.modules.length)s.push('Modul aktif: '+d.modules.join(', ')+'.');";
const vip = anchor + "\n if(d.vip&&d.vip.length)s.push('VIP (harga dalam koin, masa aktif hari): '+d.vip.map(function(v){return v.name+' '+rp(v.price_coins)+' koin/'+v.days+' hari'+(v.is_open===false?' (ditutup)':'')+(v.privileges&&v.privileges.length?' hak: '+v.privileges.join(', '):'')}).join('; ')+'.');";
if (s.includes(anchor) && !s.includes('VIP (harga dalam koin')) { s = s.replace(anchor, vip); n++; }
if (s.includes("if(d.rooms&&d.rooms.jumlah!=null)s.push('Room voice saat ini: '+d.rooms.jumlah+'.');")) {
  s = s.replace("if(d.rooms&&d.rooms.jumlah!=null)s.push('Room voice saat ini: '+d.rooms.jumlah+'.');",
    "if(d.rooms&&d.rooms.jumlah!=null)s.push('Room voice: '+d.rooms.jumlah+' total'+(d.rooms.terbuka!=null?', '+d.rooms.terbuka+' terbuka':'')+'.');");
  n++;
}
fs.writeFileSync(p, s);
console.log('PATCH_APPLIED=' + n);
JS
docker cp /tmp/ai-patch.js web-ai:/tmp/ai-patch.js >/dev/null 2>&1
echo "A_patch=$(docker exec web-ai node /tmp/ai-patch.js 2>&1 | tail -1)"
docker restart web-ai >/dev/null 2>&1
sleep 6
echo "B_jalan=$(docker logs --tail 3 web-ai 2>&1 | tail -1 | cut -c1-90)"
echo "C_tanya:"
curl -sS -m 60 -X POST https://ai.yahllaachat.my.id/api/chat -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"Berapa harga VIP 5 dan apa saja hak VIP 7? Jawab singkat."}]}' | head -c 700
echo
echo "DIAG_SELESAI"

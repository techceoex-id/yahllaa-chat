const fs = require('fs');
const p = process.argv[2] || '/app/server.js';
let s = fs.readFileSync(p, 'utf8');
let n = 0;
const a = "process.env.AI_CONTEXT||''";
if (s.indexOf(a) !== -1) {
  s = s.split(a).join("process.env.AI_CONTEXT||'https://api.yahllaachat.my.id/ai-context.json'");
  n++;
}
const anchor = " if(d.modules&&d.modules.length)s.push('Modul aktif: '+d.modules.join(', ')+'.');";
const vip = anchor + "\n if(d.vip&&d.vip.length)s.push('VIP (harga dalam koin, masa aktif hari): '+d.vip.map(function(v){return v.name+' '+rp(v.price_coins)+' koin/'+v.days+' hari'+(v.is_open===false?' (ditutup)':'')+(v.privileges&&v.privileges.length?' hak: '+v.privileges.join(', '):'')}).join('; ')+'.');";
if (s.indexOf(anchor) !== -1 && s.indexOf('VIP (harga dalam koin') === -1) {
  s = s.split(anchor).join(vip);
  n++;
}
const rooms = "if(d.rooms&&d.rooms.jumlah!=null)s.push('Room voice saat ini: '+d.rooms.jumlah+'.');";
if (s.indexOf(rooms) !== -1) {
  s = s.split(rooms).join("if(d.rooms&&d.rooms.jumlah!=null)s.push('Room voice: '+d.rooms.jumlah+' total'+(d.rooms.terbuka!=null?', '+d.rooms.terbuka+' terbuka':'')+'.');");
  n++;
}

// the env value may still point at the old coin package endpoint: the app data file wins
const reCtx = /const CTX=\(process\.env\.AI_CONTEXT\|\|'[^']*'\)\.trim\(\);/;
if (reCtx.test(s)) {
  s = s.replace(reCtx, "const CTX='https://api.yahllaachat.my.id/ai-context.json';");
  n++;
}

fs.writeFileSync(p, s);
console.log('PATCH_APPLIED=' + n);

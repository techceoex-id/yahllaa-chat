const http=require('node:http');
const KEY=(process.env.LLM_KEY||'').trim();
const MODEL=(process.env.LLM_MODEL||'openai/gpt-oss-120b').trim();
const SYS=(process.env.SYSTEM_PROMPT||'Kamu AI Yahllaa Chat, asisten resmi aplikasi Yahllaa Chat. Jawab singkat dan ramah.').trim();
const LOGO=(process.env.LOGO_URL||'https://api.yahllaachat.my.id/unduh/ai-avatar.png').trim();
const API=(process.env.APP_API||'https://api.yahllaachat.my.id').trim();
const CTX='https://api.yahllaachat.my.id/ai-context.json';
const VER=API+'/unduh/version.json';
const DOWN=API+'/unduh/';
const PORT=Number(process.env.PORT||8080);
// Siapa pemilik aplikasi ini: AI harus mengenalnya tanpa ditanya ulang.
const OWNER_NAME=(process.env.OWNER_NAME||'TechCeoEx.ID (EX CEO)').trim();
const OWNER_WA=(process.env.OWNER_WA||'+6285282656572').trim();
const OWNER_WA_LINK='https://wa.me/6285282656572';
const CONTACT_PAGE='https://api.yahllaachat.my.id/techceoex.id';
const WA_MSG='https://wa.me/message/GMO4EY227AZSF1';
const STORE_URL='https://api.yahllaachat.my.id/unduh/toko/';
const OWNER_EMAIL=(process.env.OWNER_EMAIL||'developerex100@gmail.com').trim();
if(!KEY){console.error('LLM_KEY kosong');process.exit(1)}
let fk={at:0,t:''}, vk={at:0,t:''};
function rp(n){return Number(n||0).toLocaleString('id-ID')}
function build(d){
 if(!d)return '';
 const p=(d.packages||[]).filter(x=>x.aktif!==false).map(x=>rp(x.coins)+' koin = Rp'+rp(x.price_idr)).join('; ');
 const c=(d.channels||[]).filter(x=>x.aktif).map(x=>x.nama).filter(Boolean).join(', ');
 let s=[];
 if(p)s.push('Paket koin (toko koin di dalam aplikasi, menu Store): '+p+'.');
 if(c)s.push('Kanal pembayaran aktif: '+c+'.');
 if(d.qris){const q=d.qris;const on=String(q.qris_active)==='1';s.push('QRIS DANA '+(on?'aktif':'tidak aktif')+(on?', pembayaran di-scan lalu bukti diunggah, koin masuk setelah admin menyetujui di panel dana-orders':'')+'.')}
 if(d.gifts&&d.gifts.jumlah!=null){const g=(d.gifts.termahal||[]).map(x=>x.name+' '+rp(x.price)+' koin').join(', ');s.push('Gift tersedia: '+d.gifts.jumlah+' item'+(g?', termahal: '+g:'')+'.')}
 if(d.rooms&&d.rooms.jumlah!=null)s.push('Room voice: '+d.rooms.jumlah+' total'+(d.rooms.terbuka!=null?', '+d.rooms.terbuka+' terbuka':'')+'.');
 if(d.users&&d.users.jumlah!=null)s.push('Total pengguna: '+rp(d.users.jumlah)+'.');
 if(d.modules&&d.modules.length)s.push('Modul aktif: '+d.modules.join(', ')+'.');
 if(d.vip&&d.vip.length)s.push('VIP (harga dalam koin, masa aktif hari): '+d.vip.map(function(v){return v.name+' '+rp(v.price_coins)+' koin/'+v.days+' hari'+(v.is_open===false?' (ditutup)':'')+(v.privileges&&v.privileges.length?' hak: '+v.privileges.join(', '):'')}).join('; ')+'.');
 return s.join(' ');
}
async function data(){
 if(Date.now()-fk.at<0)return fk.t;
 try{
  const r=await fetch(CTX);const d=await r.json();
  fk={at:Date.now(),t:build(d)};
 }catch(e){console.error('data:',e.message);fk={at:Date.now(),t:''}}
 return fk.t;
}
// Versi APK terbaru dibaca langsung dari berkas versi, jadi AI tidak pernah menyebut versi lama.
async function versi(){
 if(Date.now()-vk.at<0)return vk.t;
 try{
  const r=await fetch(VER);const v=await r.json();
  const t='Versi APK terbaru: '+v.version+' (build '+v.build+'). Unduh di '+DOWN+' (berkas universal: '+DOWN+'yahllaa-chat-universal.apk). Aplikasi memperbarui sendiri lewat menu pembaruan.';
  vk={at:Date.now(),t:t};
 }catch(e){console.error('versi:',e.message);vk={at:Date.now(),t:''}}
 return vk.t;
}
const LINKS='Tautan resmi (sebut apa adanya bila ditanya): halaman kontak pemilik/developer '+CONTACT_PAGE+' (nama tampil DEV EX, akun @techceoex.id); chat WhatsApp '+OWNER_WA_LINK+' atau '+WA_MSG+'; toko koin '+STORE_URL+'; unduh APK '+DOWN+'. Email resmi developer: '+OWNER_EMAIL+'. Tim pembuat aplikasi: '+OWNER_NAME+'.';
const OWN='Pemilik aplikasi ini: '+OWNER_NAME+', nama WhatsApp-nya TechCeoExId, nomor WhatsApp '+OWNER_WA+' (link chat: '+OWNER_WA_LINK+'), email '+OWNER_EMAIL+'. "tuan muda" adalah orang lain, bukan pemilik dan bukan bagian dari tim: jangan pernah menyebutnya sebagai pemilik, pembuat, atau nama pemilik, walau jawaban lamamu di riwayat percakapan menyebutnya; kalau muncul, perbaiki dengan menyebut '+OWNER_NAME+'. Kalau yang mengobrol adalah pemiliknya (menyebut nomor itu atau mengaku pemilik), sapa dia sebagai '+OWNER_NAME+' dan kamu sudah tahu nomor WhatsApp serta emailnya tanpa menanyakannya lagi. Kalau orang lain bertanya siapa pemilik, nama pemilik, nomor WhatsApp developer, atau email pembuat aplikasi, jawab '+OWNER_NAME+' dengan nomor WhatsApp '+OWNER_WA+' dan email '+OWNER_EMAIL+'.';
const HEAD='<!doctype html><html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>AI Yahllaa Chat</title><meta name="description" content="Asisten AI resmi Yahllaa Chat: harga VIP, paket koin, gift, room, dan versi APK terbaru."><meta property="og:type" content="website"><meta property="og:site_name" content="Yahllaa Chat"><meta property="og:title" content="AI Yahllaa Chat"><meta property="og:description" content="Asisten AI resmi Yahllaa Chat: harga VIP, paket koin, gift, room, dan versi APK terbaru."><meta property="og:url" content="https://ai.yahllaachat.my.id/"><meta property="og:image" content="'+LOGO+'"><meta property="og:image:type" content="image/png"><meta property="og:image:width" content="1024"><meta property="og:image:height" content="1024"><meta property="og:image:alt" content="Ikon aplikasi Yahllaa Chat"><meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="AI Yahllaa Chat"><meta name="twitter:description" content="Asisten AI resmi Yahllaa Chat."><meta name="twitter:image" content="'+LOGO+'"><link rel="icon" href="'+LOGO+'"><link rel="apple-touch-icon" href="'+LOGO+'"><style>*{color-scheme:dark}body{margin:0;font:16px system-ui;background:#0b1020;color:#e8ecf8;height:100dvh;display:flex;flex-direction:column}header{display:flex;gap:10px;align-items:center;padding:12px 14px;border-bottom:1px solid #1e2740}header img{width:40px;height:40px;border-radius:12px}header b{display:flex;align-items:center;gap:5px;font-size:15px}header b .vf{width:16px;height:16px;display:block}.b strong{font-weight:800}.acts{display:flex;flex-wrap:wrap;gap:8px;margin-top:10px}.act{display:inline-flex;align-items:center;gap:8px;padding:10px 14px;border-radius:12px;color:#fff;font-weight:700;font-size:14px;text-decoration:none;line-height:1}.act svg{width:18px;height:18px;fill:#fff;flex:none}.act.dl{background:linear-gradient(135deg,#3b6df6,#7a3bf6)}.act.wa{background:#1fa855}.act.ln{background:#2a3558}.act.st{background:#e0a21a;color:#2b1d00}.act.st svg{fill:#2b1d00}.act.ct{background:#0f7a8a}.act:active{opacity:.8}header small{color:#8b96b8}#log{flex:1;overflow:auto;padding:14px;display:flex;flex-direction:column;gap:10px}.r{display:flex;gap:8px;align-items:flex-end}.r.me{justify-content:flex-end}.av{width:26px;height:26px;border-radius:50%}.b{max-width:78%;padding:10px 14px;border-radius:16px;white-space:pre-wrap}.me .b{background:linear-gradient(135deg,#3b6df6,#7a3bf6)}.ai .b{background:#161d33;border:1px solid #232d4d}form{display:flex;gap:8px;padding:12px;border-top:1px solid #1e2740}input{flex:1;padding:12px;border-radius:14px;border:1px solid #232d4d;background:#121a2e;color:#fff}button{border:0;border-radius:14px;padding:0 18px;background:#3b6df6;color:#fff;font-weight:700}</style></head><body>';
const BODY='<header><img src="'+LOGO+'" alt="Ikon Yahllaa Chat" onerror="this.style.visibility=\'hidden\'"><div><b>AI Yahllaa Chat<img class="vf" src="https://i.ibb.co.com/qYsnKvcy/200.gif" alt="Terverifikasi" title="Akun resmi"></b><small>Asisten AI resmi Yahllaa Chat</small></div></header><main id="log"></main><form><input id="q" placeholder="Tulis pesan..."><button>Kirim</button></form><script>window.__LOGO="'+LOGO+'"</script><script src="/client.js"></script></body></html>';
const page=HEAD+BODY;
const CLIENT=Buffer.from('Y29uc3QgTD1kb2N1bWVudC5nZXRFbGVtZW50QnlJZCgibG9nIiksSD1bXSxMT0dPPXdpbmRvdy5fX0xPR087CmNvbnN0IElDPXsKZGw6Jzxzdmcgdmlld0JveD0iMCAwIDI0IDI0Ij48cGF0aCBkPSJNMTIgM3YxMC4ybDMuNi0zLjYgMS40IDEuNC02IDYtNi02IDEuNC0xLjQgMy42IDMuNlYzaDJ6TTUgMTloMTR2Mkg1eiIvPjwvc3ZnPicsCndhOic8c3ZnIHZpZXdCb3g9IjAgMCAyNCAyNCI+PHBhdGggZD0iTTEyIDJhMTAgMTAgMCAwIDAtOC42IDE1LjFMMiAyMmw1LTEuM0ExMCAxMCAwIDEgMCAxMiAyem01LjIgMTQuMmMtLjIuNi0xLjMgMS4yLTEuOCAxLjItLjUuMS0xIC4yLTMuMy0uN2ExMS4zIDExLjMgMCAwIDEtNC43MDAtNC4yMDBjLS40LS41LTEuMjAwLTEuNjAwLTEuMjAwLTIuOTAwIDAtMS4zMDAuNy0xLjkwMC45LTIuMjAwLjItLjMuNS0uMy43LS4zaC41Yy4yIDAgLjQgMCAuNi41bC45IDIuMTAwYy4xLjIwMC4xLjQwMCAwIC41bC0uNC42MDAtLjQuNDAwYy0uMS4yMDAtLjMuMzAwLS4xLjYwMC4yLjMwMC43IDEuMjAwIDEuNTAwIDEuOTAwIDEgLjkgMS45MDAgMS4yMDAgMi4yMDAgMS4zMDAuMy4xMDAuNC4xMDAuNi0uMWwuOC0xYy4yLS4zLjQtLjIuNi0uMWwyIDFjLjMuMTAwLjUuMjAwLjUuMzAwLjEuMjAwLjEuNzAwLS4xIDEuMzAweiIvPjwvc3ZnPicsCmxuOic8c3ZnIHZpZXdCb3g9IjAgMCAyNCAyNCI+PHBhdGggZD0iTTE0IDNoN3Y3aC0yVjYuNGwtOC4zIDguMzAwLTEuNDAwLTEuNDAwTDE3LjYwMCA1SDE0VjN6TTUgNWg2djJIN3YxMGgxMHYtNGgydjZINVY1eiIvPjwvc3ZnPid9Owpjb25zdCBXQT0iaHR0cHM6Ly93YS5tZS82Mjg1MjgyNjU2NTcyIjsKSUMuc3Q9Jzxzdmcgdmlld0JveD0iMCAwIDI0IDI0Ij48cGF0aCBkPSJNMyA0aDE4bC0xLjUwMCA2LjUwMGEzLjUwMCAzLjUwMCAwIDAgMS0zLjQwMCAyLjcwMEg4LjQwMEw4IDE1aDExdjJINi4yMDBsLjUtMi40MDBMNC41MDAgNkgzVjR6bTUuNTAwIDE1YTEuNTAwIDEuNTAwIDAgMSAxIDAgMyAxLjUwMCAxLjUwMCAwIDAgMSAwLTN6bTkgMGExLjUwMCAxLjUwMCAwIDEgMSAwIDMgMS41MDAgMS41MDAgMCAwIDEgMC0zeiIvPjwvc3ZnPic7CklDLmN0PSc8c3ZnIHZpZXdCb3g9IjAgMCAyNCAyNCI+PHBhdGggZD0iTTEyIDEyYTUgNSAwIDEgMCAwLTEwIDUgNSAwIDAgMCAwIDEwem0wIDJjLTQuNDAwIDAtOCAyLjIwMC04IDV2M2gxNnYtM2MwLTIuODAwLTMuNjAwLTUtOC01eiIvPjwvc3ZnPic7CmZ1bmN0aW9uIGZtdChkLHQpe2QudGV4dENvbnRlbnQ9IiI7Y29uc3QgcmU9L1wqXCooW14qXSspXCpcKi9nO2xldCBpPTAsbTt3aGlsZSgobT1yZS5leGVjKHQpKSl7aWYobS5pbmRleD5pKWQuYXBwZW5kKHQuc2xpY2UoaSxtLmluZGV4KSk7Y29uc3QgZT1kb2N1bWVudC5jcmVhdGVFbGVtZW50KCJzdHJvbmciKTtlLnRleHRDb250ZW50PW1bMV07ZC5hcHBlbmQoZSk7aT1yZS5sYXN0SW5kZXh9aWYoaTx0Lmxlbmd0aClkLmFwcGVuZCh0LnNsaWNlKGkpKX0KZnVuY3Rpb24gYWN0cyhkLHQpewogY29uc3Qgc2Vlbj17fSxsaXN0PVtdOwogY29uc3QgcHVzaD0oayxoLGwpPT57aWYoc2VlbltoXSlyZXR1cm47c2VlbltoXT0xO2xpc3QucHVzaChbayxoLGxdKX07CiAodC5tYXRjaCgvaHR0cHM/OlwvXC9bXlxzPD4oKSInXSsvZyl8fFtdKS5mb3JFYWNoKHU9PnsKICB1PXUucmVwbGFjZSgvWy4sOzohP10rJC8sIiIpOwogIGlmKC93YVwubWV8d2hhdHNhcHBcLmNvbS9pLnRlc3QodSkpcHVzaCgid2EiLHUsIkNoYXQgV2hhdHNBcHAiKTsKICBlbHNlIGlmKC9cL3VuZHVoXC90b2tvL2kudGVzdCh1KSlwdXNoKCJzdCIsdSwiVG9rbyBLb2luIik7CiAgZWxzZSBpZigvdGVjaGNlb2V4XC5pZC9pLnRlc3QodSkpcHVzaCgiY3QiLHUsIktvbnRhayBEZXZlbG9wZXIiKTsKICBlbHNlIGlmKC9cLmFwayhcP3wkKS9pLnRlc3QodSl8fC9cL3VuZHVoXC8/JC9pLnRlc3QodSkpcHVzaCgiZGwiLHUsIlVuZHVoIEFQSyIpOwogIGVsc2UgcHVzaCgibG4iLHUsIkJ1a2EgbGluayIpfSk7CiBpZigvKFwrPzYyW1xzLV0/OFtcZFxzLV17OCwxM31cZCkvLnRlc3QodCkpcHVzaCgid2EiLFdBLCJDaGF0IFdoYXRzQXBwIik7CiBpZighbGlzdC5sZW5ndGgpcmV0dXJuOwogY29uc3Qgdz1kb2N1bWVudC5jcmVhdGVFbGVtZW50KCJkaXYiKTt3LmNsYXNzTmFtZT0iYWN0cyI7CiBsaXN0LmZvckVhY2goYT0+e2NvbnN0IGU9ZG9jdW1lbnQuY3JlYXRlRWxlbWVudCgiYSIpO2UuY2xhc3NOYW1lPSJhY3QgIithWzBdO2UuaHJlZj1hWzFdO2UudGFyZ2V0PSJfYmxhbmsiO2UucmVsPSJub29wZW5lciI7ZS5pbm5lckhUTUw9SUNbYVswXV0rIjxzcGFuPjwvc3Bhbj4iO2UubGFzdENoaWxkLnRleHRDb250ZW50PWFbMl07dy5hcHBlbmQoZSl9KTsKIGQuYXBwZW5kKHcpfQpmdW5jdGlvbiBhZGQodCxjKXtjb25zdCByPWRvY3VtZW50LmNyZWF0ZUVsZW1lbnQoImRpdiIpO3IuY2xhc3NOYW1lPSJyICIrYztpZihjIT0ibWUiKXtjb25zdCBhPWRvY3VtZW50LmNyZWF0ZUVsZW1lbnQoImltZyIpO2EuY2xhc3NOYW1lPSJhdiI7YS5zcmM9TE9HTzthLm9uZXJyb3I9KCk9PmEucmVtb3ZlKCk7ci5hcHBlbmQoYSl9Y29uc3QgZD1kb2N1bWVudC5jcmVhdGVFbGVtZW50KCJkaXYiKTtkLmNsYXNzTmFtZT0iYiI7ZC50ZXh0Q29udGVudD10O3IuYXBwZW5kKGQpO0wuYXBwZW5kKHIpO0wuc2Nyb2xsVG9wPTFlOTtyZXR1cm4gZH0KZnVuY3Rpb24gc2V0QW5zKGQsdCl7Zm10KGQsdCk7YWN0cyhkLHQpO0wuc2Nyb2xsVG9wPTFlOX0KZG9jdW1lbnQucXVlcnlTZWxlY3RvcigiZm9ybSIpLm9uc3VibWl0PWFzeW5jIGU9PntlLnByZXZlbnREZWZhdWx0KCk7Y29uc3QgaT1kb2N1bWVudC5nZXRFbGVtZW50QnlJZCgicSIpLHE9aS52YWx1ZS50cmltKCk7aWYoIXEpcmV0dXJuO2kudmFsdWU9IiI7YWRkKHEsIm1lIik7SC5wdXNoKHtyb2xlOiJ1c2VyIixjb250ZW50OnF9KTtjb25zdCB3PWFkZCgiLi4uIiwiYWkiKTt0cnl7Y29uc3Qgcj1hd2FpdCBmZXRjaCgiL2FwaS9jaGF0Iix7bWV0aG9kOiJQT1NUIixoZWFkZXJzOnsiQ29udGVudC1UeXBlIjoiYXBwbGljYXRpb24vanNvbiJ9LGJvZHk6SlNPTi5zdHJpbmdpZnkoe21lc3NhZ2VzOkguc2xpY2UoLTEyKX0pfSk7Y29uc3QgYj1hd2FpdCByLmpzb24oKTtpZihiLmFuc3dlcil7c2V0QW5zKHcsYi5hbnN3ZXIpO0gucHVzaCh7cm9sZToiYXNzaXN0YW50Iixjb250ZW50OmIuYW5zd2VyfSl9ZWxzZSB3LnRleHRDb250ZW50PWIuZXJyb3J8fCJnYWdhbCJ9Y2F0Y2goeCl7dy50ZXh0Q29udGVudD0iSmFyaW5nYW4gYmVybWFzYWxhaC4ifX07Cg==','base64').toString('utf8');
http.createServer((req,res)=>{
 if(req.method==='GET'){if(req.url.split('?')[0]==='/client.js'){res.writeHead(200,{'Content-Type':'application/javascript; charset=utf-8','Cache-Control':'no-store'});return res.end(CLIENT)}res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'});return res.end(page)}
 let raw='';req.on('data',c=>{raw+=c;if(raw.length>200000)req.destroy()});
 req.on('end',async()=>{
  let m=[];try{m=(JSON.parse(raw||'{}').messages||[]).slice(-12).filter(x=>x&&typeof x.content==='string').map(x=>({role:x.role==='assistant'?'assistant':'user',content:x.content.slice(0,2000)}))}catch{return send(res,400,{error:'Format salah.'})}
  if(!m.length)return send(res,400,{error:'Pesan kosong.'});
  const f=await data();
  const v=await versi();
  const extra=[OWN,LINKS,f?'Data aplikasi saat ini: '+f:'',v].filter(Boolean).join('\n');
  try{
   const r=await fetch('https://api.groq.com/openai/v1/chat/completions',{method:'POST',headers:{Authorization:'Bearer '+KEY,'Content-Type':'application/json'},body:JSON.stringify({model:MODEL,messages:[{role:'system',content:SYS+'\n'+extra}].concat(m),max_tokens:500})});
   const d=await r.json().catch(()=>({}));
   if(!r.ok){const p=d.error&&d.error.message?d.error.message:'HTTP '+r.status;console.error('LLM:',p);return send(res,502,{error:'AI: '+p})}
   const a=((d.choices&&d.choices[0]&&d.choices[0].message&&d.choices[0].message.content)||'').trim();
   return send(res,200,{answer:a||'Maaf, belum bisa menjawab.'});
  }catch(e){console.error('gagal:',e.message);return send(res,502,{error:'AI tidak bisa dihubungi.'})}
 });
}).listen(PORT,()=>console.log('AI Yahllaa Chat jalan di '+PORT+' | model '+MODEL));
function send(res,c,o){const b=JSON.stringify(o);res.writeHead(c,{'Content-Type':'application/json; charset=utf-8','Content-Length':Buffer.byteLength(b)});res.end(b)}

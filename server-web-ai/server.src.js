const http=require('node:http');
const KEY=(process.env.LLM_KEY||'').trim();
const MODEL=(process.env.LLM_MODEL||'openai/gpt-oss-120b').trim();
const VMODEL=(process.env.VISION_MODEL||'qwen/qwen3.8-27b').trim();
const SYS=((process.env.SYSTEM_PROMPT||'Kamu AI Yahllaa Chat, asisten resmi aplikasi Yahllaa Chat. Jawab singkat dan ramah.')+' Selalu jawab dalam bahasa yang dipakai pengguna pada pesan terakhir: kalau dia menulis bahasa Inggris, jawab sepenuhnya dalam bahasa Inggris; kalau bahasa Indonesia, jawab dalam bahasa Indonesia; bahasa lain juga diikuti. Jangan menerjemahkan ke bahasa Indonesia kalau pengguna berbahasa Inggris, dan jangan mengganti bahasa di tengah jawaban.').trim();
const LOGO=(process.env.LOGO_URL||'https://api.yahllaachat.my.id/unduh/ai-avatar.png').trim();
const API=(process.env.APP_API||'https://api.yahllaachat.my.id').trim();
const CTX='https://api.yahllaachat.my.id/ai-context.json';
const VER=API+'/unduh/version.json';
const DOWN=API+'/unduh/';
const PORT=Number(process.env.PORT||8080);
const GID=(process.env.GOOGLE_CLIENT_ID||'').trim();
const WAJIB_LOGIN=(process.env.REQUIRE_LOGIN||'0')==='1';
const fs=require('fs'),crypto=require('crypto');
const KEYF='/opt/web-ai/.authkey';
let KF=KEYF,AKEY='';try{AKEY=fs.readFileSync(KF,'utf8').trim()}catch(e){KF='./.authkey';try{AKEY=fs.readFileSync(KF,'utf8').trim()}catch(e2){} }
if(!AKEY){AKEY=crypto.randomBytes(32).toString('hex');try{fs.writeFileSync(KF,AKEY,{mode:0o600})}catch(e){console.error('authkey:',e.message)}}
function ttd(o){const p=Buffer.from(JSON.stringify(o)).toString('base64url');return p+'.'+crypto.createHmac('sha256',AKEY).update(p).digest('base64url')}
function buka(t){try{const[p,sg]=String(t||'').split('.');if(!p||!sg)return null;const h=crypto.createHmac('sha256',AKEY).update(p).digest('base64url');if(h.length!==sg.length||!crypto.timingSafeEqual(Buffer.from(h),Buffer.from(sg)))return null;const o=JSON.parse(Buffer.from(p,'base64url').toString('utf8'));if(!o.exp||o.exp<Date.now())return null;return o}catch(e){return null}}
function kuki(req,n){const c=String(req.headers.cookie||'');for(const b of c.split(';')){const i=b.indexOf('=');if(i>0&&b.slice(0,i).trim()===n)return decodeURIComponent(b.slice(i+1).trim())}return ''}
function sesi(req){return buka(kuki(req,'yh_sesi'))}
// Siapa pemilik aplikasi ini: AI harus mengenalnya tanpa ditanya ulang.
const OWNER_NAME=(process.env.OWNER_NAME||'TechCeoEx.ID (EX CEO)').trim();
const OWNER_WA=(process.env.OWNER_WA||'+6285282656572').trim();
const OWNER_WA_LINK='https://wa.me/6285282656572';
const CONTACT_PAGE='https://api.yahllaachat.my.id/techceoex.id';
const WA_MSG='https://wa.me/message/GMO4EY227AZSF1';
const STORE_URL='https://api.yahllaachat.my.id/unduh/toko/';
const CHANNEL='https://whatsapp.com/channel/0029VbDuXAl8V0tiXa6erf1s';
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
const TECH='Fakta teknis aplikasi (WAJIB benar, jangan mengarang): Yahllaa Chat dibangun dengan Flutter menggunakan bahasa Dart untuk aplikasi Android dan iOS, jadi bukan Kotlin native, bukan Java, dan bukan Jetpack Compose. Kotlin hanya dipakai sedikit sebagai kode pendukung bawaan Android dan plugin pemutar animasi. Server (backend) dibangun dengan PHP memakai Laravel dengan struktur modul, Firebase hanya dipakai untuk notifikasi push dan pelaporan error, bukan backend utama atau database. Kalau ditanya detail teknis yang tidak ada di sini, katakan tidak tahu, jangan menebak.';
const LINKS='Tautan resmi (sebut apa adanya bila ditanya): halaman kontak pemilik/developer '+CONTACT_PAGE+' (nama tampil DEV EX, akun @techceoex.id); chat WhatsApp '+OWNER_WA_LINK+' atau '+WA_MSG+'; saluran WhatsApp resmi (pengumuman, update APK, promo) '+CHANNEL+'; toko koin '+STORE_URL+'; unduh APK '+DOWN+'. Email resmi developer: '+OWNER_EMAIL+'. Tim pembuat aplikasi: '+OWNER_NAME+'.';
const OWN='Pemilik aplikasi ini: '+OWNER_NAME+', nama WhatsApp-nya TechCeoExId, nomor WhatsApp '+OWNER_WA+' (link chat: '+OWNER_WA_LINK+'), email '+OWNER_EMAIL+'. "tuan muda" adalah orang lain, bukan pemilik dan bukan bagian dari tim: jangan pernah menyebutnya sebagai pemilik, pembuat, atau nama pemilik, walau jawaban lamamu di riwayat percakapan menyebutnya; kalau muncul, perbaiki dengan menyebut '+OWNER_NAME+'. Kalau yang mengobrol adalah pemiliknya (menyebut nomor itu atau mengaku pemilik), sapa dia sebagai '+OWNER_NAME+' dan kamu sudah tahu nomor WhatsApp serta emailnya tanpa menanyakannya lagi. Kalau orang lain bertanya siapa pemilik, nama pemilik, nomor WhatsApp developer, atau email pembuat aplikasi, jawab '+OWNER_NAME+' dengan nomor WhatsApp '+OWNER_WA+' dan email '+OWNER_EMAIL+'.';
const HEAD='<!doctype html><html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>AI Yahllaa Chat</title><meta name="description" content="Asisten AI resmi Yahllaa Chat: harga VIP, paket koin, gift, room, dan versi APK terbaru."><meta property="og:type" content="website"><meta property="og:site_name" content="Yahllaa Chat"><meta property="og:title" content="AI Yahllaa Chat"><meta property="og:description" content="Asisten AI resmi Yahllaa Chat: harga VIP, paket koin, gift, room, dan versi APK terbaru."><meta property="og:url" content="https://ai.yahllaachat.my.id/"><meta property="og:image" content="'+LOGO+'"><meta property="og:image:type" content="image/png"><meta property="og:image:width" content="1024"><meta property="og:image:height" content="1024"><meta property="og:image:alt" content="Ikon aplikasi Yahllaa Chat"><meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="AI Yahllaa Chat"><meta name="twitter:description" content="Asisten AI resmi Yahllaa Chat."><meta name="twitter:image" content="'+LOGO+'"><link rel="icon" href="'+LOGO+'"><link rel="manifest" href="/manifest.webmanifest"><meta name="theme-color" content="#0b1020"><meta name="mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-title" content="AI Yahllaa"><link rel="apple-touch-icon" href="/apple-touch-icon.png"><style>*{color-scheme:dark}body{margin:0;font:16px system-ui;background:#0b1020;color:#e8ecf8;height:100dvh;display:flex;flex-direction:column}header{display:flex;gap:10px;align-items:center;padding:12px 14px;border-bottom:1px solid #1e2740}header img{width:40px;height:40px;border-radius:12px}header b{display:flex;align-items:center;gap:5px;font-size:15px}header b .vf{width:16px;height:16px;display:block}.b strong{font-weight:800}.acts{display:flex;flex-wrap:wrap;gap:8px;margin-top:10px}.act{display:inline-flex;align-items:center;gap:8px;padding:10px 14px;border-radius:12px;color:#fff;font-weight:700;font-size:14px;text-decoration:none;line-height:1}.act svg{width:18px;height:18px;fill:#fff;flex:none}.act.dl{background:linear-gradient(135deg,#3b6df6,#7a3bf6)}.act.wa{background:#1fa855}.act.ln{background:#2a3558}.act.st{background:#e0a21a;color:#2b1d00}.act.st svg{fill:#2b1d00}.act.ct{background:#0f7a8a}.act:active{opacity:.8}.auth{display:flex;align-items:center;gap:8px;margin-left:auto}.auth .masuk{border:1px solid #2a3a5c;background:#16203a;color:#dbe4f7;font-weight:700;font-size:13px;padding:9px 14px;border-radius:999px;cursor:pointer}.auth .masuk:active{opacity:.75}.auth .ava{width:30px;height:30px;border-radius:50%;object-fit:cover;border:1px solid #2a3a5c}.auth .nm{font-size:13px;font-weight:700;color:#dbe4f7;max-width:110px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.auth .keluar{border:0;background:transparent;color:#7f8db3;font-size:12px;font-weight:700;cursor:pointer}.clip{flex:none;width:46px;height:46px;border-radius:14px;border:1px solid #26314f;background:#121a30;display:flex;align-items:center;justify-content:center;cursor:pointer}.clip svg{width:22px;height:22px;fill:#9fb0d8}.clip:active{opacity:.7}.prev{display:none;gap:8px;padding:8px 12px 0;flex-wrap:wrap}.prev.on{display:flex}.prev div{position:relative}.prev img{width:56px;height:56px;object-fit:cover;border-radius:10px;border:1px solid #26314f}.prev b{position:absolute;top:-6px;right:-6px;width:20px;height:20px;border-radius:50%;background:#e5484d;color:#fff;font-size:13px;line-height:20px;text-align:center;cursor:pointer}.me img.pic{display:block;max-width:180px;max-height:180px;border-radius:12px;margin-bottom:6px}.foot{display:flex;gap:10px;justify-content:center;padding:0 12px 12px;font-size:12px;color:#5d6d8a}.foot a{color:#7f8db3;text-decoration:none}.foot a:active{opacity:.7}.vf{cursor:pointer}.ov{position:fixed;inset:0;background:rgba(3,6,14,.6);display:none;align-items:flex-end;justify-content:center;z-index:50}.ov.on{display:flex}.vk{width:100%;max-width:520px;background:#111a2b;border:1px solid #22304c;border-bottom:0;border-radius:22px 22px 0 0;padding:10px 20px 24px;text-align:center;box-shadow:0 -18px 60px rgba(0,0,0,.65);animation:naik .22s ease-out}@keyframes naik{from{transform:translateY(28px);opacity:.6}to{transform:translateY(0);opacity:1}}.vk .drag{width:38px;height:4px;border-radius:2px;background:#3a4767;margin:2px auto 18px}.vk .big{width:96px;height:96px;display:flex;align-items:center;justify-content:center;margin:0 auto 18px}.vk .big img{width:60px;height:60px;object-fit:contain;display:block}.vk h3{margin:0 0 14px;font-size:18px;font-weight:800;color:#eaf0ff}.vk p{margin:0 0 20px;font-size:14px;line-height:1.6;color:#c3cde6;text-align:left}.vk .hijau{display:flex;align-items:center;justify-content:center;gap:10px;width:100%;padding:15px;border-radius:14px;background:#1fa855;color:#fff;font-weight:800;font-size:15px;text-decoration:none}.vk .hijau svg{width:20px;height:20px;fill:#fff}.vk .lain{display:flex;align-items:center;justify-content:center;gap:8px;width:100%;margin-top:10px;padding:13px;border-radius:14px;border:1px solid #26314f;background:#16203a;color:#cfd8ef;font-weight:700;font-size:14px;text-decoration:none}.vk .tutup{display:block;width:100%;margin-top:10px;padding:12px;border:0;background:transparent;color:#8b96b8;font-weight:700;font-size:14px;cursor:pointer}header small{color:#8b96b8}#log{flex:1;overflow:auto;padding:14px;display:flex;flex-direction:column;gap:10px}.r{display:flex;gap:8px;align-items:flex-end}.r.me{justify-content:flex-end}.av{width:26px;height:26px;border-radius:50%}.b{max-width:78%;padding:10px 14px;border-radius:16px;white-space:pre-wrap}.me .b{background:linear-gradient(135deg,#3b6df6,#7a3bf6)}.ai .b{background:#161d33;border:1px solid #232d4d}form{display:flex;gap:8px;padding:12px;border-top:1px solid #1e2740}input{flex:1;padding:12px;border-radius:14px;border:1px solid #232d4d;background:#121a2e;color:#fff}button{border:0;border-radius:14px;padding:0 18px;background:#3b6df6;color:#fff;font-weight:700}</style></head><body>';
const BODY='<header><img src="'+LOGO+'" alt="Ikon Yahllaa Chat" onerror="this.style.visibility=\'hidden\'"><div><b>AI Yahllaa Chat<img class="vf" src="https://i.ibb.co.com/qYsnKvcy/200.gif" alt="Terverifikasi" title="Akun resmi"></b><small>Asisten AI resmi Yahllaa Chat</small></div><span class="auth" id="auth"></span></header><main id="log"></main><div class="prev" id="prev"></div><form><label class="clip" for="f" title="Kirim foto"><svg viewBox="0 0 24 24"><path d="M21 19V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2zM8.500 13.500l2.500 3 3.500-4.500 4.500 6H5l3.500-4.500z"/></svg></label><input id="f" type="file" accept="image/*" multiple hidden><input id="q" placeholder="Tulis pesan..."><button>Kirim</button></form><div class="foot"><a href="__CH__" target="_blank" rel="noopener">Saluran resmi</a> &middot; <a href="https://api.yahllaachat.my.id/techceoex.id" target="_blank" rel="noopener">Kontak developer</a></div><script>window.__LOGO="'+LOGO+'"</script><script src="/client.js"></script></body></html>';
const page=HEAD+BODY;
const CLIENT=Buffer.from('@@CLIENT_B64@@','base64').toString('utf8');
const ASSETS={'/client.js':{t:'application/javascript; charset=utf-8',c:'no-store',b:CLIENT},'/manifest.webmanifest':{t:'application/manifest+json; charset=utf-8',c:'no-cache',b:Buffer.from('@@MANIFEST_B64@@','base64')},'/sw.js':{t:'application/javascript; charset=utf-8',c:'no-cache',b:Buffer.from('@@SW_B64@@','base64')},'/icon-192.png':{t:'image/png',c:'public,max-age=86400',b:Buffer.from('@@I192@@','base64')},'/icon-512.png':{t:'image/png',c:'public,max-age=86400',b:Buffer.from('@@I512@@','base64')},'/icon-maskable-512.png':{t:'image/png',c:'public,max-age=86400',b:Buffer.from('@@IMASK@@','base64')},'/apple-touch-icon.png':{t:'image/png',c:'public,max-age=86400',b:Buffer.from('@@I180@@','base64')}};
http.createServer((req,res)=>{
 const U=req.url.split('?')[0];
if(req.method==='GET'&&U==='/auth/config'){return send(res,200,{clientId:GID,required:WAJIB_LOGIN})}
if(req.method==='GET'&&U==='/auth/me'){const s0=sesi(req);return send(res,200,{user:s0?{name:s0.name,email:s0.email,picture:s0.picture}:null})}
if(req.method==='POST'&&U==='/auth/logout'){res.writeHead(200,{'Content-Type':'application/json','Set-Cookie':'yh_sesi=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax'});return res.end('{"ok":true}')}
if(req.method==='POST'&&U==='/auth/google'){let b0='';req.on('data',c=>{b0+=c;if(b0.length>20000)req.destroy()});req.on('end',async()=>{try{const cr=(JSON.parse(b0||'{}').credential||'').trim();if(!cr)return send(res,400,{error:'Token kosong.'});if(!GID)return send(res,400,{error:'Login Google belum diaktifkan.'});const tr=await fetch('https://oauth2.googleapis.com/tokeninfo?id_token='+encodeURIComponent(cr));const td=await tr.json().catch(()=>({}));if(!tr.ok||!td.sub)return send(res,401,{error:'Token tidak sah.'});if(String(td.aud)!==GID)return send(res,401,{error:'Token bukan untuk aplikasi ini.'});if(String(td.email_verified)==='false')return send(res,403,{error:'Email belum diverifikasi Google.'});const u0={name:(td.name||td.given_name||'Pengguna').slice(0,60),email:(td.email||'').slice(0,120),picture:(td.picture||'').slice(0,300),sub:String(td.sub).slice(0,60),exp:Date.now()+1000*60*60*24*30};const ck='yh_sesi='+encodeURIComponent(ttd(u0))+'; Path=/; Max-Age=2592000; HttpOnly; Secure; SameSite=Lax';res.writeHead(200,{'Content-Type':'application/json','Set-Cookie':ck});return res.end(JSON.stringify({user:{name:u0.name,email:u0.email,picture:u0.picture}}))}catch(e){return send(res,400,{error:'Gagal masuk.'})}});return}
if(req.method==='GET'){const u=req.url.split('?')[0];if(ASSETS[u]){const a=ASSETS[u];res.writeHead(200,{'Content-Type':a.t,'Cache-Control':a.c});return res.end(a.b)}res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'});return res.end(page)}
 let raw='';req.on('data',c=>{raw+=c;if(raw.length>3500000)req.destroy()});
 req.on('end',async()=>{
  let m=[],imgs=[];try{const J=JSON.parse(raw||'{}');m=(J.messages||[]).slice(-12).filter(x=>x&&typeof x.content==='string').map(x=>({role:x.role==='assistant'?'assistant':'user',content:x.content.slice(0,2000)}));imgs=(Array.isArray(J.images)?J.images:[]).filter(u=>typeof u==='string'&&/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+\/=]+$/.test(u)&&u.length<1400000).slice(0,3)}catch{return send(res,400,{error:'Format salah.'})}
  const SES=sesi(req);
  if(WAJIB_LOGIN&&!SES)return send(res,401,{error:'Silakan masuk dengan Google dulu.'});
  if(!m.length&&!imgs.length)return send(res,400,{error:'Pesan kosong.'});
  if(!m.length)m=[{role:'user',content:'Tolong baca foto ini.'}];
  const f=await data();
  const v=await versi();
  const extra=[OWN,LINKS,TECH,(SES?'Pengguna yang sedang masuk: '+SES.name+' ('+SES.email+'). Sapa dia dengan namanya kalau perlu.':''),f?'Data aplikasi saat ini: '+f:'',v].filter(Boolean).join('\n');
  try{
   const r=await fetch('https://api.groq.com/openai/v1/chat/completions',{method:'POST',headers:{Authorization:'Bearer '+KEY,'Content-Type':'application/json'},body:JSON.stringify(imgs.length?{model:VMODEL,messages:[{role:'system',content:SYS+'\n'+extra+'\nPengguna mengirim foto. Baca isi foto dengan teliti (termasuk tulisan, pesan error, atau tangkapan layar) lalu jawab pertanyaannya dalam bahasa pengguna. Kalau foto tidak jelas, katakan apa adanya dan jangan mengarang.'}].concat(m.slice(0,-1)).concat([{role:'user',content:[{type:'text',text:m[m.length-1].content}].concat(imgs.map(u=>({type:'image_url',image_url:{url:u}})))}]),max_tokens:700}:{model:MODEL,messages:[{role:'system',content:SYS+'\n'+extra}].concat(m),max_tokens:500})});
   const d=await r.json().catch(()=>({}));
   if(!r.ok){const p=d.error&&d.error.message?d.error.message:'HTTP '+r.status;console.error('LLM:',p);return send(res,502,{error:'AI: '+p})}
   const a=((d.choices&&d.choices[0]&&d.choices[0].message&&d.choices[0].message.content)||'').trim();
   return send(res,200,{answer:a||'Maaf, belum bisa menjawab.'});
  }catch(e){console.error('gagal:',e.message);return send(res,502,{error:'AI tidak bisa dihubungi.'})}
 });
}).listen(PORT,()=>console.log('AI Yahllaa Chat jalan di '+PORT+' | model '+MODEL));
function send(res,c,o){const b=JSON.stringify(o);res.writeHead(c,{'Content-Type':'application/json; charset=utf-8','Content-Length':Buffer.byteLength(b)});res.end(b)}

const L=document.getElementById("log"),H=[],LOGO=window.__LOGO;
const IC={
dl:'<svg viewBox="0 0 24 24"><path d="M12 3v10.2l3.6-3.6 1.4 1.4-6 6-6-6 1.4-1.4 3.6 3.6V3h2zM5 19h14v2H5z"/></svg>',
wa:'<svg viewBox="0 0 24 24"><path d="M12 2a10 10 0 0 0-8.6 15.1L2 22l5-1.3A10 10 0 1 0 12 2zm5.2 14.2c-.2.6-1.3 1.2-1.8 1.2-.5.1-1 .2-3.3-.7a11.3 11.3 0 0 1-4.700-4.200c-.4-.5-1.200-1.600-1.200-2.900 0-1.300.7-1.900.9-2.200.2-.3.5-.3.7-.3h.5c.2 0 .4 0 .6.5l.9 2.100c.1.200.1.400 0 .5l-.4.600-.4.400c-.1.200-.3.300-.1.600.2.300.7 1.200 1.500 1.900 1 .9 1.900 1.200 2.200 1.300.3.100.4.100.6-.1l.8-1c.2-.3.4-.2.6-.1l2 1c.3.100.5.200.5.300.1.200.1.700-.1 1.300z"/></svg>',
ln:'<svg viewBox="0 0 24 24"><path d="M14 3h7v7h-2V6.4l-8.3 8.300-1.400-1.400L17.600 5H14V3zM5 5h6v2H7v10h10v-4h2v6H5V5z"/></svg>'};
const WA="https://wa.me/6285282656572";
IC.st='<svg viewBox="0 0 24 24"><path d="M3 4h18l-1.500 6.500a3.500 3.500 0 0 1-3.400 2.700H8.400L8 15h11v2H6.200l.5-2.400L4.500 6H3V4zm5.500 15a1.500 1.500 0 1 1 0 3 1.500 1.500 0 0 1 0-3zm9 0a1.500 1.500 0 1 1 0 3 1.500 1.500 0 0 1 0-3z"/></svg>';
IC.ct='<svg viewBox="0 0 24 24"><path d="M12 12a5 5 0 1 0 0-10 5 5 0 0 0 0 10zm0 2c-4.400 0-8 2.200-8 5v3h16v-3c0-2.800-3.600-5-8-5z"/></svg>';
function fmt(d,t){d.textContent="";const re=/\*\*([^*]+)\*\*/g;let i=0,m;while((m=re.exec(t))){if(m.index>i)d.append(t.slice(i,m.index));const e=document.createElement("strong");e.textContent=m[1];d.append(e);i=re.lastIndex}if(i<t.length)d.append(t.slice(i))}
function acts(d,t){
 const seen={},list=[];
 const push=(k,h,l)=>{if(seen[h])return;seen[h]=1;list.push([k,h,l])};
 (t.match(/https?:\/\/[^\s<>()"']+/g)||[]).forEach(u=>{
  u=u.replace(/[.,;:!?]+$/,"");
  if(/wa\.me|whatsapp\.com/i.test(u))push("wa",u,"Hubungi developer");
  else if(/\/unduh\/toko/i.test(u))push("st",u,"Toko Koin");
  else if(/techceoex\.id/i.test(u))push("ct",u,"Kontak Developer");
  else if(/\.apk(\?|$)/i.test(u)||/\/unduh\/?$/i.test(u))push("dl",u,"Unduh APK");
  else push("ln",u,"Buka link")});
 if(/(\+?62[\s-]?8[\d\s-]{8,13}\d)/.test(t))push("wa",WA,"Hubungi developer");
 if(!list.length)return;
 const w=document.createElement("div");w.className="acts";
 list.forEach(a=>{const e=document.createElement("a");e.className="act "+a[0];e.href=a[1];e.target="_blank";e.rel="noopener";e.innerHTML=IC[a[0]]+"<span></span>";e.lastChild.textContent=a[2];w.append(e)});
 d.append(w)}
function add(t,c){const r=document.createElement("div");r.className="r "+c;if(c!="me"){const a=document.createElement("img");a.className="av";a.src=LOGO;a.onerror=()=>a.remove();r.append(a)}const d=document.createElement("div");d.className="b";d.textContent=t;r.append(d);L.append(r);L.scrollTop=1e9;return d}
function setAns(d,t){fmt(d,t);acts(d,t);L.scrollTop=1e9}
const PV=document.getElementById("prev"),FI=document.getElementById("f");let PIC=[];
function drawPrev(){PV.textContent="";PIC.forEach((u,i)=>{const d=document.createElement("div"),m=document.createElement("img"),x=document.createElement("b");m.src=u;x.textContent="\u00d7";x.onclick=()=>{PIC.splice(i,1);drawPrev()};d.append(m,x);PV.append(d)});PV.classList.toggle("on",PIC.length>0)}
function kecil(file){return new Promise((ok,no)=>{const r=new FileReader();r.onerror=no;r.onload=()=>{const im=new Image();im.onerror=no;im.onload=()=>{const M=1280,k=Math.min(1,M/Math.max(im.width,im.height)),cv=document.createElement("canvas");cv.width=Math.round(im.width*k);cv.height=Math.round(im.height*k);cv.getContext("2d").drawImage(im,0,0,cv.width,cv.height);ok(cv.toDataURL("image/jpeg",.82))};im.src=r.result};r.readAsDataURL(file)})}
FI.onchange=async()=>{for(const f of Array.from(FI.files)){if(PIC.length>=3)break;try{PIC.push(await kecil(f))}catch(e){}}FI.value="";drawPrev()};
document.querySelector("form").onsubmit=async e=>{e.preventDefault();const i=document.getElementById("q"),q=i.value.trim(),im=PIC.slice();if(!q&&!im.length)return;i.value="";PIC=[];drawPrev();const bub=add(q||"(foto)","me");im.forEach(u=>{const g=document.createElement("img");g.className="pic";g.src=u;bub.prepend(g)});const teks=q||"Tolong baca foto ini dan jelaskan isinya.";H.push({role:"user",content:teks});const w=add("...","ai");try{const r=await fetch("/api/chat",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({messages:H.slice(-12),images:im})});const b=await r.json();if(b.answer){setAns(w,b.answer);H.push({role:"assistant",content:b.answer})}else w.textContent=b.error||"gagal"}catch(x){w.textContent="Jaringan bermasalah."}};

// Sheet keterangan saat centang biru diklik
const OV=document.createElement("div");
OV.className="ov";
OV.innerHTML='<div class="vk"><div class="drag"></div>'+
'<div class="big"><img src="https://i.ibb.co.com/qYsnKvcy/200.gif" alt="Terverifikasi"></div>'+
'<h3>Tentang profil terverifikasi</h3>'+
'<p>Profil ini dapat diverifikasi oleh perusahaan induk Yahllaa Chat berdasarkan aktivitasnya dan dokumen yang diberikan pemiliknya. Lencana terverifikasi ditampilkan di profil ini. Sebagian profil terverifikasi dimiliki oleh tokoh, merek, atau entitas terkemuka, sementara sebagian lainnya berlangganan Verifikasi Yahllaa Chat.</p>'+
'<a class="hijau" href="https://api.yahllaachat.my.id/techceoex.id" target="_blank" rel="noopener">'+IC.ct+'<span>Kunjungi kontak developer</span></a>'+
'<a class="lain" href="https://whatsapp.com/channel/0029VbDuXAl8V0tiXa6erf1s" target="_blank" rel="noopener">Buka saluran resmi</a>'+
'<button class="tutup" type="button">Tutup</button></div>';
document.body.append(OV);
function tutup(){OV.classList.remove("on")}
OV.addEventListener("click",e=>{if(e.target===OV||e.target.closest(".tutup"))tutup()});
document.addEventListener("keydown",e=>{if(e.key==="Escape")tutup()});
const VF=document.querySelector(".vf");
if(VF)VF.addEventListener("click",e=>{e.preventDefault();OV.classList.add("on")});
if(new URLSearchParams(location.search).has("verified"))OV.classList.add("on");
if("serviceWorker" in navigator)navigator.serviceWorker.register("/sw.js").catch(()=>{});

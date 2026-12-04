const cors={"Access-Control-Allow-Origin":"https://cardosoalberto576-lgtm.github.io","Access-Control-Allow-Headers":"authorization,apikey,content-type,x-client-info","Access-Control-Allow-Methods":"POST,OPTIONS","Content-Type":"application/json","Cache-Control":"no-store"};
const json=(v:unknown,status=200)=>new Response(JSON.stringify(v),{status,headers:cors});
const enc=new TextEncoder();
const b64=(a:Uint8Array)=>btoa(String.fromCharCode(...a)).replace(/\+/g,"-").replace(/\//g,"_").replace(/=+$/,"");
const un64=(s:string)=>Uint8Array.from(atob(s.replace(/-/g,"+").replace(/_/g,"/").padEnd(Math.ceil(s.length/4)*4,"=")),c=>c.charCodeAt(0));
const cat=(...a:Uint8Array[])=>{const r=new Uint8Array(a.reduce((s,x)=>s+x.length,0));let i=0;for(const x of a){r.set(x,i);i+=x.length}return r};
function validEndpoint(s:unknown){if(typeof s!=="string"||s.length>2048)return false;try{const u=new URL(s);return u.protocol==="https:"&&!u.username&&!u.password&&!u.port&&!u.hash&&u.pathname.length>1&&(u.hostname==="fcm.googleapis.com"||u.hostname==="updates.push.services.mozilla.com"||u.hostname==="web.push.apple.com"||u.hostname.endsWith(".push.apple.com")||u.hostname.endsWith(".notify.windows.com"))}catch{return false}}
function equal(a:string,b:string){let d=a.length^b.length;for(let i=0;i<Math.max(a.length,b.length);i++)d|=(a.charCodeAt(i)||0)^(b.charCodeAt(i)||0);return d===0}
const url=Deno.env.get("SUPABASE_URL")!,service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,anon=Deno.env.get("SUPABASE_ANON_KEY")!;
const headers={apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"};
async function db(path:string,method="GET",body?:unknown){const r=await fetch(url+"/rest/v1/"+path,{method,headers,body:body===undefined?undefined:JSON.stringify(body),signal:AbortSignal.timeout(8000)});if(!r.ok)throw Error("database "+r.status);const t=await r.text();return t?JSON.parse(t):null}
const rpc=(name:string,body:unknown)=>db("rpc/"+name,"POST",body);
let vapidPromise:Promise<any>|null=null;
async function getVapid(){if(!vapidPromise){vapidPromise=(async()=>{let s=await rpc("express_push_secret",{p_name:"vemrumo_push_vapid"});if(!s){const kp=await crypto.subtle.generateKey({name:"ECDSA",namedCurve:"P-256"},true,["sign","verify"]);const candidate=JSON.stringify({publicKey:b64(new Uint8Array(await crypto.subtle.exportKey("raw",kp.publicKey))),privateJwk:await crypto.subtle.exportKey("jwk",kp.privateKey)});s=await rpc("express_push_secret",{p_name:"vemrumo_push_vapid",p_candidate:candidate})}return JSON.parse(s)})().catch(e=>{vapidPromise=null;throw e})}return vapidPromise}
async function hkdf(ikm:Uint8Array,salt:Uint8Array,info:Uint8Array,len:number){const key=await crypto.subtle.importKey("raw",ikm,"HKDF",false,["deriveBits"]);return new Uint8Array(await crypto.subtle.deriveBits({name:"HKDF",hash:"SHA-256",salt,info},key,len*8))}
async function send(j:any,v:any){if(!validEndpoint(j.endpoint))return 410;
const ua=un64(j.p256dh),auth=un64(j.auth_key);if(ua.length!==65||ua[0]!==4||auth.length!==16)return 410;
const client=await crypto.subtle.importKey("raw",ua,{name:"ECDH",namedCurve:"P-256"},false,[]);
const ep=await crypto.subtle.generateKey({name:"ECDH",namedCurve:"P-256"},true,["deriveBits"]);
const pub=new Uint8Array(await crypto.subtle.exportKey("raw",ep.publicKey));
const shared=new Uint8Array(await crypto.subtle.deriveBits({name:"ECDH",public:client},ep.privateKey,256));
const ikm=await hkdf(shared,auth,cat(enc.encode("WebPush: info\0"),ua,pub),32);
const salt=crypto.getRandomValues(new Uint8Array(16));
const cek=await hkdf(ikm,salt,enc.encode("Content-Encoding: aes128gcm\0"),16);
const nonce=await hkdf(ikm,salt,enc.encode("Content-Encoding: nonce\0"),12);
const key=await crypto.subtle.importKey("raw",cek,"AES-GCM",false,["encrypt"]);
const payload=cat(enc.encode(JSON.stringify({kind:j.kind})),new Uint8Array([2]));
const cipher=new Uint8Array(await crypto.subtle.encrypt({name:"AES-GCM",iv:nonce,tagLength:128},key,payload));
const rs=new Uint8Array(4);new DataView(rs.buffer).setUint32(0,4096);
const body=cat(salt,rs,new Uint8Array([pub.length]),pub,cipher);
const token=b64(enc.encode(JSON.stringify({typ:"JWT",alg:"ES256"})))+"."+b64(enc.encode(JSON.stringify({aud:new URL(j.endpoint).origin,exp:Math.floor(Date.now()/1000)+43200,sub:"https://cardosoalberto576-lgtm.github.io/BTECH-EXPRESS/"})));
const signing=await crypto.subtle.importKey("jwk",v.privateJwk,{name:"ECDSA",namedCurve:"P-256"},false,["sign"]);
const sig=b64(new Uint8Array(await crypto.subtle.sign({name:"ECDSA",hash:"SHA-256"},signing,enc.encode(token))));
const res=await fetch(j.endpoint,{method:"POST",redirect:"error",headers:{Authorization:"vapid t="+token+"."+sig+", k="+v.publicKey,"Content-Encoding":"aes128gcm","Content-Type":"application/octet-stream",TTL:"600",Urgency:"normal"},body,signal:AbortSignal.timeout(6000)});
return res.status}
Deno.serve(async(req)=>{
 if(req.method==="OPTIONS")return new Response(null,{headers:cors});
 if(req.method!=="POST")return json({error:"Método inválido."},405);
 try{
 const body=await req.json();
 if(body.action==="dispatch"||body.action==="health"){
 const allowed=await rpc("express_push_consume_ticket",{p_token:req.headers.get("X-VemRumo-Dispatch")||""});
 if(allowed!==true)return json({error:"Acesso negado."},403);
 if(body.action==="health"){const v=await getVapid();const key=Deno.env.get("ORS_API_KEY")?.trim();let routeStatus=0,geocodeStatus=0,distanceMeters=null,geocodeMatches=0;
 if(key&&body.testMaps===true){try{const r=await fetch("https://api.heigit.org/openrouteservice/v2/directions/driving-car",{method:"POST",headers:{Authorization:key,"Content-Type":"application/json"},body:JSON.stringify({coordinates:[[-51.28489,-0.11088],[-51.28371,-0.11747]],radiuses:[250,250]}),signal:AbortSignal.timeout(12000)});routeStatus=r.status;if(r.ok)distanceMeters=Math.round((await r.json()).routes?.[0]?.summary?.distance)||null}catch{}
 try{const params=new URLSearchParams({text:"Rua Veiga Cabral, Mazagão, Amapá, Brasil","boundary.country":"BRA","boundary.rect.min_lon":"-51.3239","boundary.rect.max_lon":"-51.2539","boundary.rect.min_lat":"-0.15","boundary.rect.max_lat":"-0.08",size:"8"});const r=await fetch("https://api.heigit.org/pelias/v1/search?"+params,{headers:{Authorization:key},signal:AbortSignal.timeout(12000)});geocodeStatus=r.status;if(r.ok)geocodeMatches=((await r.json()).features||[]).filter((x:any)=>JSON.stringify(x.properties).toLowerCase().includes("veiga")).length}catch{}}
 return json({vapidReady:typeof v.publicKey==="string"&&un64(v.publicKey).length===65,orsKeyConfigured:!!key,routeStatus,geocodeStatus,distanceMeters,geocodeMatches})}
 const jobs=await rpc("express_push_take",{});if(!jobs?.length)return json({sent:0});
 const v=await getVapid();let sent=0;
 for(let i=0;i<jobs.length;i+=10)await Promise.allSettled(jobs.slice(i,i+10).map(async(j:any)=>{
 let status=0;try{status=await send(j,v)}catch{return}
 if(status>=200&&status<300){await db("express_push_queue?id=eq."+j.job_id,"DELETE");sent++}
 else if(status===404||status===410)await db("express_push_devices?id=eq."+j.device_id,"DELETE");
 }));return json({sent,claimed:jobs.length});
 }
 const authorization=req.headers.get("Authorization");if(!authorization)return json({error:"Entre na sua conta."},401);
 const auth=await fetch(url+"/auth/v1/user",{headers:{apikey:anon,Authorization:authorization},signal:AbortSignal.timeout(8000)});
 if(!auth.ok)return json({error:"Sessão inválida."},401);const user=await auth.json();
 if(body.action==="key"){const v=await getVapid();return json({publicKey:v.publicKey})}
 if(body.action==="register"){
 const s=body.subscription,k=s?.keys;
 if(!validEndpoint(s?.endpoint)||typeof k?.p256dh!=="string"||typeof k?.auth!=="string"||!/^[A-Za-z0-9_-]{87}$/.test(k.p256dh)||!/^[A-Za-z0-9_-]{22}$/.test(k.auth))return json({error:"Inscrição inválida."},400);
 const point=un64(k.p256dh);if(point.length!==65||point[0]!==4)return json({error:"Chave inválida."},400);
 await crypto.subtle.importKey("raw",point,{name:"ECDH",namedCurve:"P-256"},false,[]);
 const id=await rpc("express_push_register",{p_owner:user.id,p_endpoint:s.endpoint,p_p256dh:k.p256dh,p_auth:k.auth});
 if(!id)return json({error:"Não foi possível registrar aparelho."},409);
 return json({registered:true});
 }
 if(body.action==="remove"&&validEndpoint(body.endpoint)){await db("express_push_devices?owner_id=eq."+encodeURIComponent(user.id)+"&endpoint=eq."+encodeURIComponent(body.endpoint),"DELETE");return json({removed:true})}
 if(body.action==="test"&&validEndpoint(body.endpoint)){
 const devices=await db("express_push_devices?select=id&owner_id=eq."+encodeURIComponent(user.id)+"&endpoint=eq."+encodeURIComponent(body.endpoint));
 if(!devices.length)return json({error:"Ative os avisos primeiro."},409);
 const pending=await db("express_push_queue?select=id&kind=eq.test&device_id=eq."+devices[0].id+"&limit=1");
 if(!pending.length)await db("express_push_queue","POST",{device_id:devices[0].id,kind:"test"});
 return json({queued:true});
 }
 return json({error:"Ação inválida."},400)
 }catch{return json({error:"Não foi possível processar os avisos."},503)}
});
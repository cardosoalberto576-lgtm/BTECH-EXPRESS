const origin="https://cardosoalberto576-lgtm.github.io";
const cors={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization,apikey,content-type,x-client-info","Access-Control-Allow-Methods":"POST,OPTIONS","Content-Type":"application/json","Cache-Control":"no-store"};
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:cors});
const norm=(s:string)=>s.normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();
const center=[-51.2889,-0.115];
const inside=(lng:number,lat:number)=>Number.isFinite(lng)&&Number.isFinite(lat)&&Math.abs(lng-center[0])<=0.035&&Math.abs(lat-center[1])<=0.035;
const geoURL="https://api.heigit.org/pelias/v1/";
const routeURL="https://api.heigit.org/openrouteservice/v2/directions/driving-car";
async function geocode(key:string,text:string){
 const params=new URLSearchParams({text,"boundary.country":"BRA","boundary.rect.min_lon":String(center[0]-0.035),"boundary.rect.max_lon":String(center[0]+0.035),"boundary.rect.min_lat":String(center[1]-0.035),"boundary.rect.max_lat":String(center[1]+0.035),size:"8","focus.point.lon":String(center[0]),"focus.point.lat":String(center[1])});
 const res=await fetch(geoURL+"search?"+params,{headers:{Authorization:key},signal:AbortSignal.timeout(12000)});
 if(!res.ok)throw Error("geocode:"+res.status);
 const j=await res.json();return j.features||[];
}
async function routeDistance(key:string,from:number[],to:number[]){
 const res=await fetch(routeURL,{method:"POST",headers:{Authorization:key,"Content-Type":"application/json"},body:JSON.stringify({coordinates:[from,to],radiuses:[250,250]}),signal:AbortSignal.timeout(12000)});
 if(!res.ok)throw Error("routes:"+res.status);
 const j=await res.json(),d=Math.round(j.routes?.[0]?.summary?.distance);
 if(!Number.isInteger(d)||d<=0||d>15000)throw Error("distance");return d;
}
Deno.serve(async(req)=>{
 if(req.method==="OPTIONS")return new Response(null,{headers:cors});
 if(req.method!=="POST")return reply({message:"Método inválido."},405);
 try{
 const url=Deno.env.get("SUPABASE_URL"),service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),anon=Deno.env.get("SUPABASE_ANON_KEY"),maps=Deno.env.get("ORS_API_KEY")?.trim(),auth=req.headers.get("Authorization");
 if(!url||!service||!anon||!auth)return reply({message:"Entre na sua conta."},401);
 const u=await fetch(url+"/auth/v1/user",{headers:{apikey:anon,Authorization:auth},signal:AbortSignal.timeout(8000)});
 if(!u.ok)return reply({message:"Sessão inválida."},401);const user=await u.json();
 if(!maps)return reply({available:false,message:"Cálculo automático ainda não habilitado. Combine o preço com o motorista."});
 const body=await req.json(),lat=Number(body.lat),lng=Number(body.lng),destination=typeof body.destination==="string"?body.destination.trim():"",vehicle=body.vehicle??"carro";
 if(vehicle!=="carro"&&vehicle!=="moto")return reply({available:false,message:"Escolha carro ou moto."});
 if(typeof body.lat!=="number"||typeof body.lng!=="number"||!Number.isFinite(lat)||!Number.isFinite(lng)||Math.abs(lat)>90||Math.abs(lng)>180||destination.length<3||destination.length>240||body.consent!==true)return reply({available:false,message:"Informe GPS, destino e autorize o cálculo."});
 const headers={apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"};
 const gate=await fetch(url+"/rest/v1/rpc/express_urban_quote_allow",{method:"POST",headers,body:JSON.stringify({p_user:user.id}),signal:AbortSignal.timeout(8000)});
 if(!gate.ok||await gate.json()!==true)return reply({available:false,message:"Limite de consultas atingido. Tente novamente em um minuto."});
 if(!inside(lng,lat))return reply({available:false,message:"Embarque fora da área inicial de Mazagão Novo. Solicite uma corrida particular."});
 const results=await geocode(maps,destination+", Mazagão, Amapá, Brasil");
 const tokens=norm(destination).replace(/[^a-z0-9 ]/g," ").split(/\s+/).filter((s:string)=>s.length>2&&!["rua","avenida","bairro","travessa","mazagao","amapa","brasil","centro"].includes(s));
 const target=results.find((r:any)=>{const p=r.properties||{},c=r.geometry?.coordinates||[],label=norm([p.name,p.street,p.label,p.neighbourhood].filter(Boolean).join(" "));return c.length>=2&&inside(c[0],c[1])&&["address","venue","street","neighbourhood","borough"].includes(p.layer)&&tokens.length>0&&tokens.every((t:string)=>label.includes(t))&&(!p.country_a||p.country_a==="BRA")});
 if(!target)return reply({available:false,message:"Não localizamos esse destino no mapa. Tente uma rua ou ponto conhecido, ou combine o valor com o motorista."});
 const distance=await routeDistance(maps,[lng,lat],target.geometry.coordinates.slice(0,2));
 const setting=await fetch(url+"/rest/v1/express_fee_settings?id=eq.1&select=urban_minimum,urban_moto_minimum,urban_per_km",{headers,signal:AbortSignal.timeout(8000)});if(!setting.ok)throw Error("tariffs");const [s]=await setting.json();const amount=Math.round(Math.max(Number(vehicle==='moto'?s.urban_moto_minimum:s.urban_minimum),distance/1000*Number(s.urban_per_km))*100)/100;
 if(!Number.isFinite(amount)||amount<=0||amount>10000)throw Error("fare");
 const id=crypto.randomUUID();const saved=await fetch(url+"/rest/v1/express_urban_quotes",{method:"POST",headers,body:JSON.stringify({id,owner_id:user.id,lat,lng,destination,distance_m:distance,fare:amount,vehicle_type:vehicle}),signal:AbortSignal.timeout(8000)});
 if(!saved.ok)throw Error("quote");
 return reply({available:true,id,amount,vehicle,distanceMeters:distance,expiresIn:600,destinationLabel:String(target.properties?.label||destination).slice(0,240)});
 }catch(e){console.warn("urban-quote",e instanceof Error&&/^(geocode|routes):[0-9]+$|^distance$/.test(e.message)?e.message:"internal");return reply({available:false,message:"Não foi possível calcular a distância por ruas. Confira os dados ou combine com o motorista."})}
});
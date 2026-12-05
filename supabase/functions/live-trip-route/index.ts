
const cors={"Access-Control-Allow-Origin":"https://cardosoalberto576-lgtm.github.io","Access-Control-Allow-Headers":"authorization,apikey,content-type,x-client-info","Access-Control-Allow-Methods":"POST,OPTIONS","Content-Type":"application/json","Cache-Control":"no-store"};
const reply=(b:unknown,s=200)=>new Response(JSON.stringify(b),{status:s,headers:cors});
const geo="https://api.heigit.org/pelias/v1/search",route="https://api.heigit.org/openrouteservice/v2/directions/driving-car/geojson";
const point=(lat:unknown,lng:unknown)=>lat!==null&&lng!==null&&lat!==""&&lng!==""&&Number.isFinite(Number(lat))&&Number.isFinite(Number(lng))&&Math.abs(Number(lat))<=90&&Math.abs(Number(lng))<=180?[Number(lng),Number(lat)]:null;
const norm=(s:string)=>s.normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase().trim();
Deno.serve(async(req)=>{
 if(req.method==="OPTIONS")return new Response(null,{headers:cors});
 if(req.method!=="POST")return reply({message:"Método inválido"},405);
 try{
 const url=Deno.env.get("SUPABASE_URL"),anon=Deno.env.get("SUPABASE_ANON_KEY"),key=Deno.env.get("ORS_API_KEY")?.trim(),auth=req.headers.get("Authorization");
 if(!url||!anon||!auth)return reply({message:"Entre na conta"},401);
 const headers={apikey:anon,Authorization:auth,"Content-Type":"application/json"};
 const get=async(path:string)=>{const r=await fetch(url+path,{headers,signal:AbortSignal.timeout(8000)});if(!r.ok)throw Error("database");return await r.json()};
 const u=await get("/auth/v1/user"),b=await req.json();
 if(typeof b.id!=="string"||!/^[a-zA-Z0-9_-]{1,80}$/.test(b.id))return reply({message:"Pedido inválido"},400);
 const id=encodeURIComponent(b.id),[d]=await get("/rest/v1/express_deliveries?id=eq."+id+"&select=id,owner_id,driver_id,state,data");
 if(!d||!["accepted","picked"].includes(d.state)||![d.owner_id,d.driver_id].includes(u.id))return reply({message:"Viagem não disponível"},403);
 if(b.stage!==undefined&&b.stage!==d.state)return reply({available:false,message:"Viagem atualizada. Recalculando."});
 // Only the assigned driver can submit a local origin. Never persist it or expose it to the passenger.
 const driverLocal=b.origin!==undefined&&u.id===d.driver_id;
 if(b.origin!==undefined&&!driverLocal)return reply({message:"Origem local não autorizada"},403);
 const origin=b.origin,age=Date.now()-Date.parse(origin?.updatedAt);
 const local=driverLocal&&typeof origin?.lat==="number"&&typeof origin?.lng==="number"&&Number.isFinite(age)&&age>=-1000&&age<=30000?point(origin.lat,origin.lng):null;
 if(driverLocal&&!local)return reply({available:false,message:"GPS local desatualizado. Atualize a localização."});
 const [[live],[priv]]=await Promise.all([driverLocal?Promise.resolve([]):get("/rest/v1/express_live_locations?request_id=eq."+id+"&select=lat,lng,updated_at"),get("/rest/v1/express_private?id=eq."+id+"&select=data")]);
 const remoteAge=Date.now()-Date.parse(live?.updated_at);
 const from=local||(live&&Number.isFinite(remoteAge)&&remoteAge>=-1000&&remoteAge<=90000?point(live.lat,live.lng):null);
 if(!from)return reply({available:false,message:"Aguardando GPS atualizado do motorista."});
 if(!key)return reply({available:false,message:"Serviço de rotas indisponível."});
 const gate=await fetch(url+"/rest/v1/rpc/express_live_route_allow",{method:"POST",headers,body:"{}",signal:AbortSignal.timeout(8000)});
 if(!gate.ok||await gate.json()!==true)return reply({available:false,message:"Aguarde para recalcular a rota."});
 const data={...d.data,...priv?.data};
 const pin= data.kind==="passenger"&&["carro","lotacao"].includes(data.type)?point(data.destinationLat,data.destinationLng):null;
 const exact=pin&&pin[0]>=-55&&pin[0]<=-49&&pin[1]>=-2&&pin[1]<=5?pin:null;
 let target=d.state==="accepted"?point(data.lat,data.lng):exact,label=d.state==="accepted"?"Ponto de embarque":exact?"Ponto de desembarque marcado":"Destino",approximate=false;
 if(!target){
 const city=String(d.state==="accepted"?data.fromCity||"":data.toCity||"").trim(),address=String(d.state==="accepted"?data.pickup||"":data.dropoff||"").trim();
 const query=[address&&norm(address)!==norm(city)?address:"",city,"Amapá","Brasil"].filter(Boolean).join(", ");
 if(!city||query.length>500)return reply({available:false,message:"Destino não informado."});
 const params=new URLSearchParams({text:query,"boundary.country":"BRA","boundary.rect.min_lon":"-55","boundary.rect.max_lon":"-49","boundary.rect.min_lat":"-2","boundary.rect.max_lat":"5",size:"5"});
 const res=await fetch(geo+"?"+params,{headers:{Authorization:key},signal:AbortSignal.timeout(6500)});
 if(!res.ok)throw Error("geocode");
 const j=await res.json(),specific=!!address&&norm(address)!==norm(city);
 const tokens=norm(address).split(/[^a-z0-9]+/).filter((s:string)=>s.length>2&&!["rua","avenida","bairro","travessa","amapa","brasil"].includes(s));
 const match=(j.features||[]).find((f:any)=>{const p=f.properties||{},c=f.geometry?.coordinates||[],n=norm([p.name,p.label,p.locality,p.localadmin,p.county].filter(Boolean).join(" "));return !!point(c[1],c[0])&&c[0]>=-55&&c[0]<=-49&&c[1]>=-2&&c[1]<=5&&n.includes(norm(city))&&(!specific||(["address","venue","street","neighbourhood","borough"].includes(p.layer)&&tokens.length>0&&tokens.every((t:string)=>n.includes(t))))});
 if(!match)return reply({available:false,message:"Endereço não localizado. Use o Google Maps ou confirme o destino."});
 target=match.geometry.coordinates.slice(0,2);label=String(match.properties?.label||city).slice(0,240);approximate=!specific||match.properties?.layer!=="address";
 }
 const requestRoute=(options:Record<string,unknown>,timeout:number)=>fetch(route,{method:"POST",headers:{Authorization:key,"Content-Type":"application/json"},body:JSON.stringify({coordinates:[from,target],radiuses:[500,500],...options}),signal:AbortSignal.timeout(timeout)});
 let res=await requestRoute({instructions:true,language:"pt",instructions_format:"text"},8000);
 if(res.status===400||res.status===422){console.warn("live-trip-route instructions rejected",res.status);await res.body?.cancel();res=await requestRoute({instructions:false},6500);}
 if(!res.ok){console.warn("live-trip-route provider status",res.status);const message=res.status===429?"Serviço de rotas ocupado. Tentando novamente.":res.status===401||res.status===403?"Serviço de rotas indisponível. Use o mapa externo se necessário.":res.status>=500?"Serviço de rotas instável. Tentando novamente.":"Não foi possível calcular uma rota viária. Confira o destino.";return reply({available:false,message});}
 const j=await res.json(),f=j.features?.[0],s=f?.properties?.summary,c=f?.geometry?.coordinates;
 if(!Array.isArray(c)||c.length<2||!Number.isFinite(s?.distance)||!Number.isFinite(s?.duration))throw Error("route");
 const steps=(f.properties?.segments||[]).flatMap((seg:any)=>seg.steps||[]).filter((x:any)=>Array.isArray(x.way_points)&&x.way_points.length===2&&x.way_points.every((n:any)=>Number.isInteger(n)&&n>=0&&n<c.length)&&x.way_points[0]<=x.way_points[1]).map((x:any)=>({instruction:String(x.instruction||"").slice(0,300),name:String(x.name||"").slice(0,160),type:Number(x.type),distance:Number(x.distance)||0,duration:Number(x.duration)||0,wayPoints:x.way_points}));
 return reply({available:true,coordinates:c,target,label,approximate,distanceMeters:s.distance,durationSeconds:s.duration,stage:d.state,steps});
 }catch{return reply({available:false,message:"Não foi possível calcular a rota agora."})}
});

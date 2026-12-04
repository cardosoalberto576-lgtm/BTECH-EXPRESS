const origin="https://cardosoalberto576-lgtm.github.io";
const cors={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization,apikey,content-type,x-client-info","Access-Control-Allow-Methods":"POST,OPTIONS","Content-Type":"application/json","Cache-Control":"no-store"};
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:cors});
const norm=(s:string)=>s.normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();
const inMazagao=(result:any)=>{const a=result.address_components||[];return a.some((x:any)=>x.types.includes("administrative_area_level_1")&&norm(x.long_name)==="amapa")&&a.some((x:any)=>(x.types.includes("locality")||x.types.includes("administrative_area_level_2"))&&norm(x.long_name)==="mazagao")};
Deno.serve(async(req)=>{
 if(req.method==="OPTIONS")return new Response(null,{headers:cors});
 if(req.method!=="POST")return reply({message:"Método inválido."},405);
 try{
 const url=Deno.env.get("SUPABASE_URL"),service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),anon=Deno.env.get("SUPABASE_ANON_KEY"),maps=Deno.env.get("GOOGLE_MAPS_API_KEY"),auth=req.headers.get("Authorization");
 if(!url||!service||!anon||!auth)return reply({message:"Entre na sua conta."},401);
 const u=await fetch(url+"/auth/v1/user",{headers:{apikey:anon,Authorization:auth},signal:AbortSignal.timeout(8000)});
 if(!u.ok)return reply({message:"Sessão inválida."},401);const user=await u.json();
 if(!maps)return reply({available:false,message:"Cálculo automático ainda não habilitado. Combine o preço com o motorista."});
 const body=await req.json(),lat=Number(body.lat),lng=Number(body.lng),destination=typeof body.destination==="string"?body.destination.trim():"";
 if(typeof body.lat!=="number"||typeof body.lng!=="number"||!Number.isFinite(lat)||!Number.isFinite(lng)||Math.abs(lat)>90||Math.abs(lng)>180||destination.length<3||destination.length>240||body.consent!==true)return reply({available:false,message:"Informe GPS, destino e autorize o cálculo."});
 const headers={apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"};
 const gate=await fetch(url+"/rest/v1/rpc/express_urban_quote_allow",{method:"POST",headers,body:JSON.stringify({p_user:user.id}),signal:AbortSignal.timeout(8000)});
 if(!gate.ok||await gate.json()!==true)return reply({available:false,message:"Limite de consultas atingido. Tente novamente em um minuto."});
 const geo=async(q:Record<string,string>)=>{let params=new URLSearchParams({...q,key:maps,language:"pt-BR",region:"br"});let res=await fetch("https://maps.googleapis.com/maps/api/geocode/json?"+params,{signal:AbortSignal.timeout(12000)});if(!res.ok)throw Error("geocode");let j=await res.json();if(j.status!=="OK"||!j.results?.length)throw Error("geocode");return j.results};
 const [from,to]=await Promise.all([geo({latlng:lat+","+lng}),geo({address:destination+", Mazagão, Amapá, Brasil",components:"country:BR|administrative_area:Amapá"})]);
 const target=to.find((r:any)=>inMazagao(r)&&!r.partial_match&&!r.types?.some((t:string)=>["locality","administrative_area_level_2","administrative_area_level_1","country"].includes(t)));
 if(!from.some(inMazagao)||!target)return reply({available:false,message:"Não foi possível confirmar o endereço em Mazagão. Confira rua e número ou combine com o motorista."});
 const loc=target.geometry.location;
 const response=await fetch("https://routes.googleapis.com/directions/v2:computeRoutes",{method:"POST",headers:{"Content-Type":"application/json","X-Goog-Api-Key":maps,"X-Goog-FieldMask":"routes.distanceMeters"},body:JSON.stringify({origin:{location:{latLng:{latitude:lat,longitude:lng}}},destination:{location:{latLng:{latitude:loc.lat,longitude:loc.lng}}},travelMode:"DRIVE",routingPreference:"TRAFFIC_UNAWARE"}),signal:AbortSignal.timeout(12000)});
 if(!response.ok)throw Error("routes");const route=await response.json(),distance=route.routes?.[0]?.distanceMeters;
 if(!Number.isInteger(distance)||distance<=0)throw Error("distance");
 const setting=await fetch(url+"/rest/v1/express_fee_settings?id=eq.1&select=urban_minimum,urban_per_km",{headers,signal:AbortSignal.timeout(8000)});if(!setting.ok)throw Error("tariffs");const [s]=await setting.json();const amount=Math.round(Math.max(Number(s.urban_minimum),distance/1000*Number(s.urban_per_km))*100)/100;
 if(!Number.isFinite(amount)||amount<=0||amount>10000)throw Error("fare");
 const id=crypto.randomUUID();const saved=await fetch(url+"/rest/v1/express_urban_quotes",{method:"POST",headers,body:JSON.stringify({id,owner_id:user.id,lat,lng,destination,distance_m:distance,fare:amount}),signal:AbortSignal.timeout(8000)});
 if(!saved.ok)throw Error("quote");
 return reply({available:true,id,amount,distanceMeters:distance,expiresIn:600});
 }catch{return reply({available:false,message:"Não foi possível calcular a distância por ruas. Confira os dados ou combine com o motorista."})}
});
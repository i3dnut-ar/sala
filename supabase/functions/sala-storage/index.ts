// i3dNut SALA — autorización de Storage privado.
// Desplegar únicamente en un proyecto Supabase de prueba después de revisar secrets.
import { withSupabase } from "npm:@supabase/server@1";
import { parseBlob } from "npm:music-metadata@13.6.4";

const BUCKET = "ensayos-privado";
const MAX_BYTES = 50 * 1024 * 1024;
const MAX_TOTAL_BYTES = 250 * 1024 * 1024;
const MAX_FILES = 60;
const SESSION_LIMIT_FREE = 90 * 60;
const SESSION_LIMIT_PRO = 150 * 60;
const TTL = 600;
// SALA LAB: aceptar únicamente orígenes locales; nunca los dominios de producción.
const isAllowedOrigin = (origin: string | null) =>
  !origin ||
  /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin) ||
  origin === "https://i3dnut-ar.github.io";
const cors = (origin: string | null) => ({
  ...(origin && isAllowedOrigin(origin) ? { "Access-Control-Allow-Origin": origin } : {}),
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type, x-sala-cleanup-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const reply = (status: number, body: Record<string, unknown>, origin: string | null) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(origin), "Content-Type":"application/json", "Cache-Control":"no-store" } });
const fail = (status: number, error: string, origin: string | null) => reply(status,{error},origin);
const validId = (s: unknown): s is string => typeof s==="string" && /^[A-Za-z0-9]{16}$/.test(s);
const validPath = (s: unknown, id: string) => typeof s==="string" && s.startsWith(id+"/") && !s.includes("..") && /^[A-Za-z0-9]{16}\/[0-9]{2,3}-[a-z0-9-]{1,40}\.(m4a|ogg|webm|wav)$/.test(s);
const allowedMime = new Set(["audio/mp4","audio/x-m4a","audio/aac","audio/webm","audio/ogg","audio/wav","audio/mpeg"]);

async function sha256Hex(value: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, "0")).join("");
}

async function activationAllowed(db: any, req: Request, device: string) {
  const forwarded = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() || "";
  const subject = forwarded || device;
  const keyHash = await sha256Hex(subject);
  const { data, error } = await db.rpc("sala_allow_activation", { p_ip_hash: keyHash });
  return !error && data === true;
}

/**
 * Comprueba coherencia entre la duración total declarada, la línea temporal
 * de los temas y los archivos que se van a subir. Se ejecuta en prepare y
 * finalize; el plan usado siempre proviene del snapshot del servidor.
 *
 * Nota: el navegador graba offline y sube al terminar. Sin decodificar el
 * audio en el servidor no es posible demostrar criptográficamente cuánto
 * duró la captura real; esta validación evita metadatos inconsistentes,
 * duraciones omitidas y límites superados en el flujo normal.
 */
function validateSessionMetadata(metadata: any, files: any[], plan: string) {
  const maxTopicSeconds = plan === "pro" ? 9 * 60 : 7 * 60;
  const maxSessionSeconds = plan === "pro" ? SESSION_LIMIT_PRO : SESSION_LIMIT_FREE;
  const declaredDuration = Number(metadata?.duracion);
  const temas = metadata?.temas;

  if (!Number.isFinite(declaredDuration) || declaredDuration <= 0 ||
      declaredDuration > maxSessionSeconds) return "session_duration_limit";
  if (!Array.isArray(temas) || temas.length !== files.length || !files.length)
    return "invalid_metadata";

  const paths = new Set<string>();
  let previousStart = -1;
  let maxEnd = 0;

  for (const tema of temas) {
    const inicio = Number(tema?.inicio);
    const fin = Number(tema?.fin);
    const path = tema?.storage_path;
    if (!Number.isFinite(inicio) || !Number.isFinite(fin) ||
        inicio < 0 || fin <= inicio || fin - inicio > maxTopicSeconds + 3)
      return "topic_duration_limit";
    if (typeof path !== "string" || paths.has(path) ||
        !files.some((file: any) => file?.path === path))
      return "metadata_file_mismatch";
    paths.add(path);
    if (inicio + 0.001 < previousStart) return "invalid_timeline";
    previousStart = inicio;
    maxEnd = Math.max(maxEnd, fin);
  }

  // Los cortes pueden tener una pequeña diferencia por el cierre asíncrono
  // de MediaRecorder. No se acepta que un tema termine mucho después del total.
  if (maxEnd > declaredDuration + 2 || maxEnd > maxSessionSeconds + 2)
    return "session_duration_mismatch";
  if (paths.size !== files.length) return "metadata_file_mismatch";
  return null;
}

/**
 * Comprueba la duración que se puede extraer del contenido multimedia recibido.
 * No confía en los segundos declarados por el cliente. Se ejecuta sólo en
 * finalize, después de verificar que todos los objetos existen y tienen el
 * tamaño esperado. El parser inspecciona el contenedor; no decodifica el audio
 * ni ofrece una prueba criptográfica contra archivos deliberadamente reescritos.
 */
async function validateUploadedAudioDurations(db: any, files: any[], metadata: any, plan: string) {
  const maxTopicSeconds = plan === "pro" ? 9 * 60 : 7 * 60;
  const maxSessionSeconds = plan === "pro" ? SESSION_LIMIT_PRO : SESSION_LIMIT_FREE;
  const declaredDuration = Number(metadata?.duracion);
  const topics = new Map<string, any>(
    (metadata?.temas || []).map((topic: any) => [topic?.storage_path, topic])
  );
  let actualTotal = 0;

  for (const file of files) {
    const topic = topics.get(file.path);
    if (!topic) return "metadata_file_mismatch";

    const { data, error } = await db.storage.from(BUCKET).download(file.path);
    if (error || !data || Number(data.size) !== Number(file.size))
      return "audio_unreadable";

    try {
      const parsed = await parseBlob(data, { duration: true });
      const actual = Number(parsed?.format?.duration);
      if (!Number.isFinite(actual) || actual <= 0)
        return "audio_duration_unverifiable";

      const declaredTopic = Number(topic.fin) - Number(topic.inicio);
      // Hasta 3 s para redondeo, cierre asíncrono y bloques finales de MediaRecorder.
      if (actual > maxTopicSeconds + 3)
        return "audio_topic_duration_limit";
      if (Math.abs(actual - declaredTopic) > 3)
        return "audio_duration_mismatch";

      actualTotal += actual;
    } catch (_error) {
      return "audio_duration_unverifiable";
    }
  }

  // La suma del audio real no puede exceder el máximo del plan ni la duración
  // total declarada. La tolerancia contempla el pequeño solape al cortar temas.
  const tolerance = 3 * files.length;
  if (actualTotal > maxSessionSeconds + tolerance)
    return "audio_session_duration_limit";
  if (actualTotal > declaredDuration + tolerance)
    return "audio_session_duration_mismatch";
  return null;
}

Deno.serve(withSupabase({ auth: "publishable", cors: "disabled" }, async (req, ctx) => {
  const origin = req.headers.get("origin");
  if (req.method==="OPTIONS") return new Response("ok",{headers:cors(origin)});
  if (req.method!=="POST") return fail(405,"method_not_allowed",origin);
  if (origin && !isAllowedOrigin(origin)) return fail(403,"origin_not_allowed",origin);

  // La clave publicable se valida con @supabase/server. Las operaciones
  // privilegiadas quedan confinadas a este backend, nunca al navegador.
  const db=ctx.supabaseAdmin;
  let body: Record<string,unknown>;
  try { body=await req.json(); } catch { return fail(400,"invalid_json",origin); }

  try {
    if (body.action === "share") {
      const id = body.ensayoId;
      if (!validId(id)) return fail(400, "invalid_ensayo", origin);
      const { data, error } = await db.rpc("get_ensayo", { p_id: id });
      if (error) return fail(500, "share_lookup_failed", origin);
      if (!data) return fail(404, "ensayo_not_found", origin);
      return reply(200, data, origin);
    }

    if (body.action === "activate_code" || body.action === "release_device") {
      const code = typeof body.code === "string" ? body.code.trim().toUpperCase() : "";
      const device = typeof body.deviceId === "string" ? body.deviceId : "";
      if (!/^[A-Z0-9-]{4,40}$/.test(code) || !/^cel-[A-Za-z0-9]{20}$/.test(device))
        return fail(400, "invalid_activation_request", origin);
      if (!(await activationAllowed(db, req, device)))
        return fail(429, "activation_rate_limited", origin);
      if (body.action === "release_device") {
        const { data, error } = await db.rpc("liberar_dispositivo", { p_codigo: code, p_device: device });
        if (error) return fail(503, "device_release_unavailable", origin);
        if (data !== true) return fail(409, "device_release_not_found", origin);
        return reply(200, { ok: true }, origin);
      }
      const { data, error } = await db.rpc("activar_codigo", { p_codigo: code, p_device: device });
      if (error) return fail(503, "activation_unavailable", origin);
      if (!data?.ok) return reply(403, data || { ok: false, error: "invalido" }, origin);
      return reply(200, data, origin);
    }

    if(body.action==="cleanup") {
      const suppliedToken=req.headers.get("x-sala-cleanup-token") || "";
      if(!suppliedToken || suppliedToken.length<32) return fail(401,"cleanup_unauthorized",origin);
      const {data:authorized,error:authError}=await db.rpc("sala_cleanup_authorized",{p_token:suppliedToken});
      if(authError) return fail(503,"cleanup_auth_unavailable",origin);
      if(authorized!==true) return fail(401,"cleanup_unauthorized",origin);

      const {data:expired,error:expiredError}=await db.from("ensayos")
        .select("id,temas").not("expira","is",null).lte("expira",new Date().toISOString())
        .order("expira",{ascending:true}).limit(100);
      if(expiredError) return fail(500,"cleanup_lookup_failed",origin);

      const paths:string[]=[];
      for(const ensayo of (expired||[]) as any[]) {
        for(const tema of (Array.isArray(ensayo.temas)?ensayo.temas:[])) {
          const path=tema?.storage_path;
          if(tema?.storage_bucket===BUCKET && validId(ensayo.id) && validPath(path,ensayo.id)) paths.push(path);
        }
      }
      let removed=0;
      for(let i=0;i<paths.length;i+=1000) {
        const batch=paths.slice(i,i+1000);
        const {error}=await db.storage.from(BUCKET).remove(batch);
        if(error) return fail(500,"cleanup_storage_failed",origin);
        removed+=batch.length;
      }
      return reply(200,{ok:true,expiredEnsayos:expired?.length||0,removedObjects:removed},origin);
    }

    if(body.action==="prepare") {
      const id=body.ensayoId, files=body.files, metadata=body.metadata;
      if(!validId(id)||!Array.isArray(files)||files.length<1||files.length>MAX_FILES||
         !metadata||typeof metadata!=="object"||Array.isArray(metadata)) return fail(400,"invalid_request",origin);
      if(typeof (metadata as any).nombre!=="string" || !(metadata as any).nombre.trim())
        return fail(400,"invalid_metadata",origin);

      // El plan se determina en el servidor; no se confía en el navegador.
      const code=typeof body.codigo_pro==="string" ? body.codigo_pro.trim().toUpperCase() : "";
      const device=typeof body.device_id==="string" ? body.device_id : "";
      let plan="free";
      if(code) {
        if(!/^cel-[A-Za-z0-9]{20}$/.test(device)) return fail(403,"plan_not_valid",origin);
        plan="pro";
      }
      // Rechazar metadatos y archivos inválidos antes de registrar el dispositivo
      // en el código PRO. Un intento fallido no debe consumir uno de sus dos cupos.
      const metadataError=validateSessionMetadata(metadata,files as any[],plan);
      if(metadataError) return fail(400,metadataError,origin);

      let total=0;
      for(const f of files as any[]) {
        if(!f||!validPath(f.path,id)||!allowedMime.has(f.contentType)||!Number.isInteger(f.size)||f.size<1||f.size>MAX_BYTES)
          return fail(400,"invalid_file",origin);
        total+=f.size;
      }
      if(total>MAX_TOTAL_BYTES) return fail(413,"payload_too_large",origin);

      // Activar sólo después de validar toda la solicitud no privilegiada.
      if(code) {
        if (!(await activationAllowed(db, req, device))) return fail(429, "activation_rate_limited", origin);
        const {data,error}=await db.rpc("activar_codigo",{p_codigo:code,p_device:device});
        if(error||!data?.ok) return fail(403,"plan_not_valid",origin);
      }

      const expected=(files as any[]).map(f=>({path:f.path,contentType:f.contentType,size:f.size}));
      const {data:session,error:sessionError}=await db.from("sala_upload_sessions").insert({
        ensayo_id:id,expected_files:expected,
        metadata:{...(metadata as any),codigo_pro:plan==="pro"?code:null},plan_snapshot:plan
      }).select("id").single();
      if(sessionError||!session) return fail(500,"session_create_failed",origin);

      const uploads=[];
      for(const f of expected) {
        const {data,error}=await db.storage.from(BUCKET).createSignedUploadUrl(f.path);
        if(error||!data?.token) {
          await db.from("sala_upload_sessions").update({status:"failed"}).eq("id",session.id);
          return fail(500,"upload_authorization_failed",origin);
        }
        uploads.push({path:f.path,token:data.token});
      }
      await db.from("sala_upload_sessions").update({status:"uploading"}).eq("id",session.id);
      return reply(200,{sessionId:session.id,uploads,plan},origin);
    }

    if(body.action==="finalize") {
      const sessionId=body.sessionId;
      if(typeof sessionId!=="string") return fail(400,"invalid_session",origin);
      const {data:session,error}=await db.from("sala_upload_sessions").select("*").eq("id",sessionId).maybeSingle();
      if(error||!session||new Date(session.expires_at).getTime()<Date.now()) return fail(404,"session_not_found",origin);
      if(session.status==="confirmed") return reply(200,{ok:true,ensayoId:session.ensayo_id},origin);
      if(session.status!=="uploading") return fail(409,"session_not_uploading",origin);

      for(const f of session.expected_files as any[]) {
        const {data,error:infoError}=await db.storage.from(BUCKET).info(f.path);
        if(infoError||!data) return fail(409,"files_incomplete",origin);
        if(Number((data as any).size||0)!==f.size) return fail(409,"file_size_mismatch",origin);
      }
      const m=session.metadata as any;
      const metadataError=validateSessionMetadata(m,session.expected_files as any[],session.plan_snapshot);
      if(metadataError) return fail(400,metadataError,origin);
      const audioDurationError=await validateUploadedAudioDurations(
        db, session.expected_files as any[], m, session.plan_snapshot
      );
      if(audioDurationError) return fail(400,audioDurationError,origin);
      const temas=m.temas.map((t:any)=>({...t,storage_bucket:BUCKET}));
      const {data:existing}=await db.from("ensayos").select("id").eq("id",session.ensayo_id).maybeSingle();
      if(!existing) {
        const {error:insertError}=await db.from("ensayos").insert({
          id:session.ensayo_id,nombre:String(m.nombre).slice(0,120),fecha:m.fecha,
          duracion:Number(m.duracion)||0,temas,
          codigo_pro:session.plan_snapshot==="pro"?m.codigo_pro:null,
          // La vigencia se aplica en servidor: Gratis 48 horas; PRO sin vencimiento.
          expira:session.plan_snapshot==="pro"
            ? null
            : new Date(Date.now()+48*60*60*1000).toISOString()
        });
        if(insertError) return fail(500,"ensayo_finalize_failed",origin);
      }
      await db.from("sala_upload_sessions").update({status:"confirmed",confirmed_at:new Date().toISOString()}).eq("id",session.id);
      return reply(200,{ok:true,ensayoId:session.ensayo_id},origin);
    }

    if(body.action==="access") {
      const id=body.ensayoId;
      if(!validId(id)) return fail(400,"invalid_ensayo",origin);
      const {data:ensayo,error}=await db.from("ensayos").select("id,temas,expira,codigo_pro").eq("id",id).maybeSingle();
      if(error||!ensayo) return fail(404,"ensayo_not_found",origin);
      if(ensayo.expira && new Date(ensayo.expira).getTime()<Date.now()) return fail(410,"ensayo_expired",origin);
      const files=[];
      for(const tema of (ensayo.temas||[])) {
        if(!tema.storage_path || tema.storage_bucket!==BUCKET) continue;
        const {data,error:signedError}=await db.storage.from(BUCKET).createSignedUrl(tema.storage_path,TTL);
        if(signedError||!data?.signedUrl) return fail(500,"access_url_failed",origin);
        files.push({path:tema.storage_path,signedUrl:data.signedUrl});
      }
      return reply(200,{expiresIn:TTL,files},origin);
    }

    if(body.action==="download_status") {
      const id=body.ensayoId;
      if(!validId(id)) return fail(400,"invalid_ensayo",origin);
      const {data:ensayo,error}=await db.from("ensayos").select("id,expira,codigo_pro").eq("id",id).maybeSingle();
      if(error||!ensayo) return fail(404,"ensayo_not_found",origin);
      if(ensayo.expira && new Date(ensayo.expira).getTime()<Date.now()) return fail(410,"ensayo_expired",origin);
      if(ensayo.codigo_pro) return reply(200,{used:null,remaining:null,limit:null,pro:true},origin);
      const {data:quota,error:quotaError}=await db.from("sala_download_limits")
        .select("downloads_used").eq("ensayo_id",id).maybeSingle();
      if(quotaError) return fail(500,"download_quota_unavailable",origin);
      const used=Number(quota?.downloads_used||0);
      return reply(200,{used,remaining:Math.max(0,6-used),limit:6,pro:false},origin);
    }
    if(body.action==="download") {
      const id=body.ensayoId;
      if(!validId(id)) return fail(400,"invalid_ensayo",origin);
      const {data:ensayo,error}=await db.from("ensayos").select("id,temas,expira,codigo_pro").eq("id",id).maybeSingle();
      if(error||!ensayo) return fail(404,"ensayo_not_found",origin);
      if(ensayo.expira && new Date(ensayo.expira).getTime()<Date.now()) return fail(410,"ensayo_expired",origin);
      const paths=(ensayo.temas||[]).filter((t:any)=>t.storage_path&&t.storage_bucket===BUCKET).map((t:any)=>t.storage_path);
      if(!paths.length) return fail(404,"download_files_not_found",origin);
      const files=[];
      for(const path of paths) {
        const {data,error:signedError}=await db.storage.from(BUCKET).createSignedUrl(path,TTL,{download:true});
        if(signedError||!data?.signedUrl) return fail(500,"download_url_failed",origin);
        files.push({path,downloadUrl:data.signedUrl});
      }
      if(ensayo.codigo_pro) return reply(200,{files,used:null,remaining:null,limit:null,pro:true},origin);
      const {data:quota,error:quotaError}=await db.rpc("sala_consume_download",{p_ensayo_id:id});
      if(quotaError||!quota?.[0]) return fail(500,"download_quota_unavailable",origin);
      const q=quota[0];
      if(!q.allowed) return reply(429,{error:"download_limit_reached",remaining:0,used:q.downloads_used,limit:6},origin);
      return reply(200,{files,used:q.downloads_used,remaining:q.remaining,limit:6,pro:false},origin);
    }
    return fail(400,"unsupported_action",origin);
  } catch (e) {
    console.error("sala-storage failure", e instanceof Error ? e.message : "unknown");
    return fail(500,"internal_error",origin);
  }
}));

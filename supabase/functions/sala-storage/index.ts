// i3dNut SALA — Edge Function scaffold (v0.1)
// PREPARACIÓN SOLAMENTE. No desplegar todavía.
// Las operaciones quedan bloqueadas hasta conectar la validación server-side
// con las funciones/tablas reales de planes y ensayos de producción.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const url = Deno.env.get("SUPABASE_URL");
  const serviceRole = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceRole) {
    return json(500, { error: "server_configuration_missing" });
  }

  // El cliente privilegiado vive exclusivamente en el servidor.
  const admin = createClient(url, serviceRole, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const action = body.action;
  if (!["prepare", "finalize", "access"].includes(String(action))) {
    return json(400, { error: "unsupported_action" });
  }

  // IMPORTANTE:
  // No emitir signed upload URLs ni signed read URLs todavía.
  // Primero hay que integrar y probar:
  // 1) validación de código/plan en servidor (no confiar en localStorage);
  // 2) validación de propiedad y estado del ensayo;
  // 3) límites por archivo y por sesión;
  // 4) persistencia y comprobación de expected_files;
  // 5) finalize idempotente antes de publicar el ensayo.
  //
  // El bucket privado y la tabla aislada ya tienen su estructura base.
  // Este guard evita que un despliegue accidental habilite acceso incompleto.
  void admin;
  return json(501, {
    error: "not_implemented",
    message: "La autorización server-side debe integrarse antes de habilitar Storage privado.",
    action,
  });
});

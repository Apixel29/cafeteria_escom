import { createClient } from "npm:@supabase/supabase-js@2";

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

interface NotificacionRecord {
  id?: string;
  usuario_id?: string;
  pedido_id?: string;
  tipo?: string;
  titulo?: string;
  mensaje?: string;
}

function responder(datos: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(datos), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === "string"
    ? new TextEncoder().encode(input)
    : input;
  let binary = "";
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const normalized = pem
    .trim()
    .replace(/^"+|"+$/g, "")
    .replace(/\\n/g, "\n")
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(normalized);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function obtenerAccessTokenFcm(
  serviceAccount: ServiceAccount,
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: serviceAccount.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }),
  );

  const unsignedJwt = `${header}.${claimSet}`;
  const keyData = pemToArrayBuffer(serviceAccount.private_key);
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    keyData,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(unsignedJwt),
  );

  const jwt = `${unsignedJwt}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenResp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!tokenResp.ok) {
    const detalle = await tokenResp.text();
    throw new Error(`OAuth FCM error (${tokenResp.status}): ${detalle}`);
  }

  const tokenJson = await tokenResp.json();
  if (!tokenJson.access_token) {
    throw new Error("Respuesta de Google OAuth sin access_token");
  }
  return tokenJson.access_token as string;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return responder({ error: "Método no permitido" }, 405);
  }

  try {
    // 1. Verificar secreto opcional del Database Webhook.
    const expectedSecret = Deno.env.get("PUSH_WEBHOOK_SECRET");
    if (expectedSecret) {
      const receivedSecret = req.headers.get("x-webhook-secret");
      if (receivedSecret !== expectedSecret) {
        return responder({ error: "Acceso no autorizado" }, 401);
      }
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const firebaseJsonRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");

    if (!supabaseUrl || !serviceRoleKey) {
      console.error("Faltan SUPABASE_URL o SUPABASE_SERVICE_ROLE_KEY");
      return responder({ error: "Configuración de Supabase incompleta" }, 500);
    }

    let serviceAccount: ServiceAccount | null = null;
    if (firebaseJsonRaw && firebaseJsonRaw.trim().length > 0) {
      try {
        const cleaned = firebaseJsonRaw.trim();
        const parsed = JSON.parse(cleaned);
        serviceAccount = (typeof parsed === "string" ? JSON.parse(parsed) : parsed) as ServiceAccount;
      } catch (e) {
        console.error("Error parseando FIREBASE_SERVICE_ACCOUNT_JSON:", e);
        return responder(
          { error: "FIREBASE_SERVICE_ACCOUNT_JSON no es un JSON válido" },
          500,
        );
      }
    } else {
      const projectId = Deno.env.get("FIREBASE_PROJECT_ID")?.trim();
      const clientEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL")?.trim();
      const privateKey = Deno.env.get("FIREBASE_PRIVATE_KEY")?.trim();
      if (projectId && clientEmail && privateKey) {
        serviceAccount = {
          project_id: projectId,
          client_email: clientEmail,
          private_key: privateKey,
        };
      }
    }

    if (
      !serviceAccount ||
      !serviceAccount.project_id ||
      !serviceAccount.client_email ||
      !serviceAccount.private_key
    ) {
      console.error(
        "Falta configurar FIREBASE_SERVICE_ACCOUNT_JSON (o FIREBASE_PROJECT_ID / FIREBASE_CLIENT_EMAIL / FIREBASE_PRIVATE_KEY)",
      );
      return responder(
        { error: "Falta configurar FIREBASE_SERVICE_ACCOUNT_JSON con project_id, client_email y private_key" },
        500,
      );
    }

    // 2. Leer payload del Database Webhook (INSERT en public.notificaciones).
    const payload = await req.json().catch(() => null);
    const record: NotificacionRecord | null =
      payload?.record && typeof payload.record === "object"
        ? payload.record
        : payload;

    const usuarioId = typeof record?.usuario_id === "string"
      ? record.usuario_id.trim()
      : "";
    const titulo = typeof record?.titulo === "string" && record.titulo.trim()
      ? record.titulo.trim()
      : "CafeterIA ESCOM";
    const mensaje = typeof record?.mensaje === "string" && record.mensaje.trim()
      ? record.mensaje.trim()
      : "Tienes una nueva actualización de tu pedido.";

    if (!usuarioId) {
      return responder({ error: "Falta usuario_id en la notificación" }, 400);
    }

    // 3. Consultar todos los dispositivos push registrados del usuario.
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: dispositivos, error: errorTokens } = await admin
      .from("dispositivos_push")
      .select("token")
      .eq("usuario_id", usuarioId);

    if (errorTokens) {
      console.error("Error consultando dispositivos_push:", errorTokens);
      return responder({ error: "No se pudieron consultar dispositivos" }, 500);
    }

    const tokens = (dispositivos ?? [])
      .map((row) => String(row.token ?? "").trim())
      .filter((token) => token.length > 0);

    if (tokens.length === 0) {
      return responder({ ok: true, sent: 0, reason: "sin_dispositivos" });
    }

    // 4. Enviar push a cada token via FCM HTTP v1 API.
    const accessToken = await obtenerAccessTokenFcm(serviceAccount);
    const endpoint =
      `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`;

    let sent = 0;
    const invalidTokens: string[] = [];
    const fcmErrors: string[] = [];

    for (const token of tokens) {
      const fcmBody = {
        message: {
          token,
          notification: {
            title: titulo,
            body: mensaje,
          },
          data: {
            notificacion_id: String(record?.id ?? ""),
            pedido_id: String(record?.pedido_id ?? ""),
            tipo: String(record?.tipo ?? "general"),
            titulo,
            mensaje,
          },
          android: {
            priority: "HIGH",
            notification: {
              channel_id: "cafeteria_pedidos_v1",
              sound: "default",
              click_action: "FLUTTER_NOTIFICATION_CLICK",
            },
          },
          apns: {
            payload: {
              aps: {
                sound: "default",
                badge: 1,
              },
            },
          },
        },
      };

      const resp = await fetch(endpoint, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json; charset=utf-8",
        },
        body: JSON.stringify(fcmBody),
      });

      if (resp.ok) {
        sent++;
      } else {
        const errText = await resp.text();
        console.error(`FCM error (${resp.status}):`, errText);
        fcmErrors.push(`${resp.status}: ${errText}`);
        if (
          errText.includes("UNREGISTERED") ||
          errText.includes("INVALID_ARGUMENT")
        ) {
          invalidTokens.push(token);
        }
      }
    }

    // 5. Limpiar tokens caducados o desinstalados.
    if (invalidTokens.length > 0) {
      await admin
        .from("dispositivos_push")
        .delete()
        .in("token", invalidTokens);
    }

    console.log(`Push procesado para usuario ${usuarioId}: sent=${sent}, cleaned=${invalidTokens.length}`);

    return responder({
      ok: true,
      sent,
      cleaned: invalidTokens.length,
      ...(fcmErrors.length > 0 ? { fcm_errors: fcmErrors } : {}),
    });
  } catch (error) {
    console.error("Error enviando push:", error);
    return responder({ error: "Error interno enviando notificación push" }, 500);
  }
});

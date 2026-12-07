
import { createClient } from "npm:@supabase/supabase-js@2";

function responder(
  datos: Record<string, unknown>,
  status = 200,
) {
  return new Response(JSON.stringify(datos), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
    },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return responder({
      error: "Método no permitido",
    }, 405);
  }

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get(
      "SUPABASE_SERVICE_ROLE_KEY",
    );

    if (!url || !anonKey || !serviceKey) {
      return responder({
        error: "Configuración del servidor incompleta",
      }, 500);
    }

    // 1. Comprobar la sesión del solicitante.
    const authorization = req.headers.get("Authorization");

    if (!authorization?.startsWith("Bearer ")) {
      return responder({
        error: "Sesión no válida",
      }, 401);
    }

    const cliente = createClient(url, anonKey, {
      global: {
        headers: {
          Authorization: authorization,
        },
      },
      auth: {
        persistSession: false,
        autoRefreshToken: false,
      },
    });

    const token = authorization.slice(7);

    const {
      data: { user },
      error: errorAuth,
    } = await cliente.auth.getUser(token);

    if (errorAuth || !user) {
      return responder({
        error: "Sesión no válida o expirada",
      }, 401);
    }

    // 2. Verificar el rol real en la base de datos.
    const { data: permiso, error: errorPermiso } =
      await cliente
        .from("user_roles")
        .select("rol")
        .eq("user_id", user.id)
        .maybeSingle();

    if (
      errorPermiso ||
      permiso?.rol !== "administrador"
    ) {
      return responder({
        error: "Acceso no autorizado",
      }, 403);
    }

    // 3. Recibir y validar los datos.
    const datos = await req.json().catch(() => null);

    if (!datos || typeof datos !== "object") {
      return responder({
        error: "Solicitud no válida",
      }, 400);
    }

    const nombre = typeof datos.nombre === "string"
      ? datos.nombre.trim()
      : "";

    const apellidos = typeof datos.apellidos === "string"
      ? datos.apellidos.trim()
      : "";

    const correo = typeof datos.correo === "string"
      ? datos.correo.trim().toLowerCase()
      : "";

    const rol = datos.rol;

    if (
      nombre.length < 2 ||
      apellidos.length < 2 ||
      nombre.length > 100 ||
      apellidos.length > 150
    ) {
      return responder({
        error: "Nombre y apellidos no válidos",
      }, 400);
    }

    if (
      correo.length > 254 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(correo)
    ) {
      return responder({
        error: "Correo electrónico no válido",
      }, 400);
    }

    if (rol !== "cliente" && rol !== "trabajador") {
      return responder({
        error: "Tipo de cuenta no permitido",
      }, 400);
    }

    // 4. Comprobar si la cuenta ya existe.
    const { data: usuarios, error: errorConsulta } =
      await cliente.rpc("admin_listar_usuarios_detalle");

    if (errorConsulta || !Array.isArray(usuarios)) {
      return responder({
        error: "No se pudo verificar el correo",
      }, 500);
    }

    const existe = usuarios.some(
      (persona) =>
        String(persona.correo ?? "").toLowerCase() === correo,
    );

    if (existe) {
      return responder({
        error: "Ya existe una cuenta con ese correo",
      }, 409);
    }

    // 5. Cliente privilegiado, exclusivo del servidor.
    const admin = createClient(url, serviceKey, {
      auth: {
        persistSession: false,
        autoRefreshToken: false,
      },
    });

    // 6. Crear la cuenta y enviar la invitación.
    const { data: invitacion, error: errorInvitacion } =
      await admin.auth.admin.inviteUserByEmail(correo, {
        data: {
          nombre,
          apellidos,
        },
        redirectTo:
          "com.escom.cafeteriaescom://invite-callback/",
      });

    if (errorInvitacion || !invitacion.user) {
      return responder({
        error: "No se pudo enviar la invitación",
        codigo: errorInvitacion?.code ?? "invite_failed",
      }, errorInvitacion?.status ?? 400);
    }

    // 7. Configurar el perfil y rol solicitado.
    const { error: errorActualizar } = await cliente.rpc(
      "admin_actualizar_usuario",
      {
        p_usuario_id: invitacion.user.id,
        p_nombre: nombre,
        p_apellidos: apellidos,
        p_rol: rol,
      },
    );

    if (errorActualizar) {
      return responder({
        error:
          "La invitación fue enviada, pero no se pudo " +
          "configurar el perfil o rol solicitado. " +
          "Revisa la cuenta desde Usuarios y personal.",
        cuenta_creada: true,
        usuario_id: invitacion.user.id,
      }, 409);
    }

    // 8. Confirmar la operación.
    return responder({
      success: true,
      mensaje: "Invitación enviada correctamente",
      usuario_id: invitacion.user.id,
      rol,
    }, 201);

  } catch (_) {
    return responder({
      error: "Error interno del servidor",
    }, 500);
  }
});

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

    // 2. Comprobar el rol del solicitante.
    const { data: permiso, error: errorPermiso } = await cliente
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

    // 3. Recibir el identificador del usuario.
    const datos = await req.json().catch(() => null);

    const usuarioId = typeof datos?.usuario_id === "string"
      ? datos.usuario_id.trim()
      : "";

    const uuidValido =
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

    if (!uuidValido.test(usuarioId)) {
      return responder({
        error: "Identificador de usuario no válido",
      }, 400);
    }

    if (usuarioId.toLowerCase() === user.id.toLowerCase()) {
      return responder({
        error: "No puedes eliminar tu propia cuenta",
      }, 403);
    }

    // 4. Verificar las restricciones de eliminación.
    const { data: resultado, error: errorValidacion } = await cliente.rpc(
      "admin_verificar_eliminacion",
      {
        p_usuario_id: usuarioId,
      },
    );

    if (errorValidacion) {
      return responder({
        error: "No se pudo verificar la eliminación",
      }, errorValidacion.code === "42501" ? 403 : 500);
    }

    switch (resultado) {
      case "cuenta_protegida":
        return responder({
          error: "Esta cuenta está protegida",
          codigo: resultado,
        }, 403);

      case "usuario_inexistente":
        return responder({
          error: "El usuario no existe",
          codigo: resultado,
        }, 404);

      case "tiene_pedidos":
        return responder({
          error: "No se puede eliminar una cuenta con historial de pedidos",
          codigo: resultado,
        }, 409);

      case "tiene_archivos":
        return responder({
          error: "La cuenta tiene archivos asociados que deben revisarse",
          codigo: resultado,
        }, 409);

      case "permitido":
        break;

      default:
        return responder({
          error: "No se pudo autorizar la eliminación",
        }, 500);
    }

    // 5. Crear el cliente privilegiado del servidor.
    const admin = createClient(url, serviceKey, {
      auth: {
        persistSession: false,
        autoRefreshToken: false,
      },
    });

    // 6. Eliminar definitivamente la cuenta.
    const { error: errorEliminar } = await admin.auth.admin.deleteUser(
      usuarioId,
      false,
    );

    if (errorEliminar) {
      console.error(
        "Error al eliminar usuario:",
        errorEliminar.code,
      );

      return responder({
        error: "No se pudo eliminar la cuenta. Revisa sus dependencias",
        codigo: "delete_failed",
      }, 409);
    }

    // 7. Confirmar la eliminación.
    return responder({
      success: true,
      mensaje: "Usuario eliminado correctamente",
    });
  } catch (_) {
    return responder({
      error: "Error interno del servidor",
    }, 500);
  }
});

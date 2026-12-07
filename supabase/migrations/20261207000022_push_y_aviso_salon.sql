-- CafeterIA ESCOM: tokens de dispositivos push (FCM) y aviso de llegada al salon.
-- Ejecutar despues de las migraciones 01 a 21.
-- Reejecutable.

BEGIN;

-- 1. Tabla de dispositivos registrados para notificaciones push (FCM).
CREATE TABLE IF NOT EXISTS public.dispositivos_push (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  usuario_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  token text NOT NULL UNIQUE,
  plataforma text NOT NULL DEFAULT 'android'
    CHECK (plataforma IN ('android', 'ios', 'web')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_dispositivos_push_usuario
  ON public.dispositivos_push (usuario_id);

ALTER TABLE public.dispositivos_push ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.dispositivos_push FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON TABLE public.dispositivos_push TO authenticated, service_role;

DROP POLICY IF EXISTS dispositivos_push_select_own ON public.dispositivos_push;
CREATE POLICY dispositivos_push_select_own ON public.dispositivos_push
  FOR SELECT TO authenticated
  USING (usuario_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS dispositivos_push_delete_own ON public.dispositivos_push;
CREATE POLICY dispositivos_push_delete_own ON public.dispositivos_push
  FOR DELETE TO authenticated
  USING (usuario_id = (SELECT auth.uid()));

-- RPC segura para registrar o reasignar el token FCM al usuario con sesion activa.
CREATE OR REPLACE FUNCTION public.registrar_dispositivo_push(
  p_token text,
  p_plataforma text DEFAULT 'android'
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
  v_plataforma text := lower(btrim(coalesce(p_plataforma, 'android')));
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para registrar notificaciones'
      USING ERRCODE = '42501';
  END IF;

  IF char_length(v_token) NOT BETWEEN 20 AND 512 THEN
    RAISE EXCEPTION 'Token de dispositivo inválido';
  END IF;

  IF v_plataforma NOT IN ('android', 'ios', 'web') THEN
    v_plataforma := 'android';
  END IF;

  INSERT INTO public.dispositivos_push (usuario_id, token, plataforma, updated_at)
  VALUES (v_uid, v_token, v_plataforma, now())
  ON CONFLICT (token) DO UPDATE
    SET usuario_id = EXCLUDED.usuario_id,
        plataforma = EXCLUDED.plataforma,
        updated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_dispositivo_push(text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_dispositivo_push(text, text)
  TO authenticated;

-- RPC segura para desvincular el token FCM al cerrar sesion.
CREATE OR REPLACE FUNCTION public.eliminar_dispositivo_push(
  p_token text
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
BEGIN
  IF v_uid IS NULL OR v_token = '' THEN
    RETURN;
  END IF;

  DELETE FROM public.dispositivos_push
  WHERE token = v_token
    AND usuario_id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.eliminar_dispositivo_push(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.eliminar_dispositivo_push(text)
  TO authenticated;

-- 2. Aviso del personal cuando llega afuera del salon del cliente.
ALTER TABLE public.pedidos
  ADD COLUMN IF NOT EXISTS aviso_salon_at timestamptz;

CREATE OR REPLACE FUNCTION public.personal_avisar_llegada_salon(
  p_pedido_id uuid
)
RETURNS timestamptz
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_pedido record;
  v_ahora timestamptz;
  v_ref text;
  v_salon text;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol IN ('trabajador', 'administrador')
  ) THEN
    RAISE EXCEPTION 'No tienes acceso para avisar entregas al salón'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.id, p.cliente_id, p.tipo_entrega, p.salon, p.estado, p.aviso_salon_at
  INTO v_pedido
  FROM public.pedidos p
  WHERE p.id = p_pedido_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_pedido.tipo_entrega IS DISTINCT FROM 'salon' THEN
    RAISE EXCEPTION 'Este aviso solo aplica para pedidos con entrega al salón';
  END IF;

  IF v_pedido.estado IS DISTINCT FROM 'listo' THEN
    RAISE EXCEPTION 'Marca el pedido como listo antes de avisar que ya estás afuera del salón';
  END IF;

  IF v_pedido.aviso_salon_at IS NOT NULL
     AND v_pedido.aviso_salon_at > now() - interval '60 seconds' THEN
    RAISE EXCEPTION 'Ya avisaste al cliente hace menos de un minuto. Espera unos segundos para volver a notificar.';
  END IF;

  UPDATE public.pedidos
  SET aviso_salon_at = now(),
      updated_at = now()
  WHERE id = p_pedido_id
  RETURNING aviso_salon_at INTO v_ahora;

  v_ref := left(v_pedido.id::text, 8);
  v_salon := nullif(btrim(coalesce(v_pedido.salon, '')), '');

  INSERT INTO public.notificaciones
    (usuario_id, pedido_id, tipo, titulo, mensaje)
  VALUES (
    v_pedido.cliente_id,
    v_pedido.id,
    'llegada_salon',
    '¡Ya estamos afuera de tu salón!',
    'Pedido #' || v_ref || ': El personal ya llegó afuera' ||
      CASE WHEN v_salon IS NOT NULL THEN ' del salón ' || v_salon ELSE ' de tu salón' END ||
      '. Sal con tu código QR para recibir tu pedido.'
  );

  RETURN v_ahora;
END;
$$;

REVOKE ALL ON FUNCTION public.personal_avisar_llegada_salon(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_avisar_llegada_salon(uuid)
  TO authenticated;

COMMIT;

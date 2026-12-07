-- CafeterIA ESCOM v1.1 - Estados de pedido (pendiente, preparando, listo, entregado, cancelado)
-- y cancelacion por parte del cliente antes de que pase a 'preparando'.
-- Ejecutar desde Supabase SQL Editor una sola vez.
-- Reejecutable.

BEGIN;

-- 1. Reemplazar el CHECK de estado en public.pedidos migrando 'completado' -> 'entregado'.
DO $$
DECLARE
  v_constraint TEXT;
BEGIN
  FOR v_constraint IN
    SELECT c.conname
    FROM pg_constraint c
    WHERE c.conrelid = 'public.pedidos'::regclass
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%estado%'
      AND c.conname <> 'pedidos_cancelacion_justificada'
  LOOP
    EXECUTE format('ALTER TABLE public.pedidos DROP CONSTRAINT IF EXISTS %I', v_constraint);
  END LOOP;
END;
$$;

UPDATE public.pedidos
SET estado = 'entregado', updated_at = now()
WHERE estado = 'completado';

ALTER TABLE public.pedidos
  ADD CONSTRAINT pedidos_estado_valido
  CHECK (estado IN ('pendiente', 'preparando', 'listo', 'entregado', 'cancelado'));

-- 2. Actualizar RPC de personal para soportar pendiente, preparando, listo, entregado y cancelado.
CREATE OR REPLACE FUNCTION public.personal_actualizar_pedido(
  p_pedido_id UUID,
  p_accion TEXT,
  p_motivo TEXT DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_estado TEXT;
  v_accion TEXT := lower(btrim(coalesce(p_accion, '')));
  v_motivo TEXT := nullif(btrim(coalesce(p_motivo, '')), '');
  v_det RECORD;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol IN ('trabajador', 'administrador')
  ) THEN
    RAISE EXCEPTION 'No tienes acceso a la gestión de pedidos'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.estado INTO v_estado
  FROM public.pedidos p
  WHERE p.id = p_pedido_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_accion IN ('pendiente', 'preparando', 'listo', 'entregado') THEN
    IF v_estado = 'cancelado' THEN
      RAISE EXCEPTION 'Un pedido cancelado no puede reactivarse';
    END IF;
    IF v_estado = 'entregado' AND v_accion <> 'entregado' THEN
      RAISE EXCEPTION 'Un pedido ya entregado no puede cambiar de estado';
    END IF;

    UPDATE public.pedidos
    SET estado = v_accion, updated_at = now()
    WHERE id = p_pedido_id;

    -- Si el personal marca entregado manualmente, invalidar el QR para que no se reutilice.
    IF v_accion = 'entregado' THEN
      UPDATE public.pedido_entrega_codigos
      SET codigo = gen_random_uuid()
      WHERE pedido_id = p_pedido_id;
    END IF;

  ELSIF v_accion = 'cancelado' THEN
    IF v_estado NOT IN ('pendiente', 'preparando', 'listo') THEN
      RAISE EXCEPTION 'Este pedido ya no se puede cancelar';
    END IF;
    IF v_motivo IS NULL OR char_length(v_motivo) < 5 THEN
      RAISE EXCEPTION 'Escribe un motivo de al menos 5 caracteres';
    END IF;

    UPDATE public.pedidos
    SET estado = 'cancelado',
        motivo_cancelacion = v_motivo,
        updated_at = now()
    WHERE id = p_pedido_id;

    -- Devolver existencias al inventario UNA SOLA VEZ.
    FOR v_det IN
      SELECT d.producto_id, sum(d.cantidad)::INTEGER AS cantidad
      FROM public.pedido_detalles d
      WHERE d.pedido_id = p_pedido_id
      GROUP BY d.producto_id
      ORDER BY d.producto_id
    LOOP
      UPDATE public.productos
      SET stock = stock + v_det.cantidad
      WHERE id = v_det.producto_id;
    END LOOP;

  ELSE
    RAISE EXCEPTION 'Estado no válido. Usa pendiente, preparando, listo, entregado o cancelado.';
  END IF;

  RETURN v_accion;
END;
$$;

REVOKE ALL ON FUNCTION public.personal_actualizar_pedido(UUID,TEXT,TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_actualizar_pedido(UUID,TEXT,TEXT)
  TO authenticated;

-- 3. Actualizar confirmacion de entrega por QR para marcar 'entregado'.
CREATE OR REPLACE FUNCTION public.personal_confirmar_entrega(p_codigo UUID)
RETURNS UUID
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_pedido_id UUID;
  v_estado TEXT;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol IN ('trabajador', 'administrador')
  ) THEN
    RAISE EXCEPTION 'Acceso no autorizado para confirmar entregas'
      USING ERRCODE = '42501';
  END IF;

  SELECT c.pedido_id INTO v_pedido_id
  FROM public.pedido_entrega_codigos c
  WHERE c.codigo = p_codigo
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'QR inválido o ya utilizado';
  END IF;

  SELECT p.estado INTO v_estado
  FROM public.pedidos p
  WHERE p.id = v_pedido_id
  FOR UPDATE;

  IF v_estado IS DISTINCT FROM 'listo' THEN
    RAISE EXCEPTION 'El pedido debe estar listo para entregarse';
  END IF;

  UPDATE public.pedidos
  SET estado = 'entregado', updated_at = now()
  WHERE id = v_pedido_id;

  UPDATE public.pedido_entrega_codigos
  SET codigo = gen_random_uuid()
  WHERE pedido_id = v_pedido_id;

  RETURN v_pedido_id;
END;
$$;

REVOKE ALL ON FUNCTION public.personal_confirmar_entrega(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_confirmar_entrega(UUID)
  TO authenticated;

-- 4. Nueva RPC para que el cliente cancele su pedido SOLO mientras siga en 'pendiente'.
CREATE OR REPLACE FUNCTION public.cliente_cancelar_pedido(
  p_pedido_id UUID,
  p_motivo TEXT DEFAULT 'Cancelado por el cliente'
)
RETURNS TEXT
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_cliente_id UUID := auth.uid();
  v_pedido RECORD;
  v_motivo TEXT := nullif(btrim(coalesce(p_motivo, '')), '');
  v_det RECORD;
BEGIN
  IF v_cliente_id IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para cancelar tu pedido'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.id, p.cliente_id, p.estado
  INTO v_pedido
  FROM public.pedidos p
  WHERE p.id = p_pedido_id
  FOR UPDATE;

  IF NOT FOUND OR v_pedido.cliente_id <> v_cliente_id THEN
    RAISE EXCEPTION 'Pedido no encontrado'
      USING ERRCODE = '42501';
  END IF;

  IF v_pedido.estado = 'preparando' THEN
    RAISE EXCEPTION 'Tu pedido ya está en preparación y no puede cancelarse.';
  ELSIF v_pedido.estado <> 'pendiente' THEN
    RAISE EXCEPTION 'Solo puedes cancelar pedidos que aún estén pendientes.';
  END IF;

  IF v_motivo IS NULL OR char_length(v_motivo) < 5 THEN
    v_motivo := 'Cancelado por el cliente';
  END IF;

  UPDATE public.pedidos
  SET estado = 'cancelado',
      motivo_cancelacion = v_motivo,
      updated_at = now()
  WHERE id = p_pedido_id;

  -- Devolver existencias al inventario UNA SOLA VEZ.
  FOR v_det IN
    SELECT d.producto_id, sum(d.cantidad)::INTEGER AS cantidad
    FROM public.pedido_detalles d
    WHERE d.pedido_id = p_pedido_id
    GROUP BY d.producto_id
    ORDER BY d.producto_id
  LOOP
    UPDATE public.productos
    SET stock = stock + v_det.cantidad
    WHERE id = v_det.producto_id;
  END LOOP;

  RETURN 'cancelado';
END;
$$;

REVOKE ALL ON FUNCTION public.cliente_cancelar_pedido(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cliente_cancelar_pedido(UUID, TEXT)
  TO authenticated;

COMMIT;

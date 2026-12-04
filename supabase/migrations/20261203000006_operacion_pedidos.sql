-- CafeterIA ESCOM v1.1 — Panel de operaciones.
-- Requiere tablas public.pedidos, public.pedido_detalles, public.productos,
-- y roles de public.user_roles.
-- No modifica cuentas ni crea pedidos de prueba.
-- Permite marcar LISTO y CANCELAR con motivo (sin completar hasta implementar QR).

BEGIN;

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
  -- Siempre validar permiso en el servidor: nunca confiar solo en Flutter.
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol IN ('trabajador', 'administrador')
  ) THEN
    RAISE EXCEPTION 'No tienes acceso a la gestión de pedidos'
      USING ERRCODE = '42501';
  END IF;

  -- Bloquear el pedido para que dos operadores no cambien su estado a la vez.
  SELECT p.estado INTO v_estado
  FROM public.pedidos p
  WHERE p.id = p_pedido_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_accion = 'listo' THEN
    IF v_estado <> 'pendiente' THEN
      RAISE EXCEPTION 'Solo se puede preparar un pedido pendiente';
    END IF;

    UPDATE public.pedidos
    SET estado = 'listo', updated_at = now()
    WHERE id = p_pedido_id;

  ELSIF v_accion = 'cancelado' THEN
    IF v_estado NOT IN ('pendiente', 'listo') THEN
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

    -- La cancelación devuelve inventario UNA SOLA VEZ.
    -- Una segunda llamada fallará por el estado cancelado.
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
    RAISE EXCEPTION 'Operación no permitida. La entrega se confirmará con QR.';
  END IF;

  RETURN v_accion;
END;
$$;

REVOKE ALL ON FUNCTION public.personal_actualizar_pedido(UUID,TEXT,TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_actualizar_pedido(UUID,TEXT,TEXT)
  TO authenticated;

COMMIT;

-- Consultas opcionales de solo lectura en SQL Editor:
-- SELECT estado, tipo_entrega, salon, total FROM public.pedidos ORDER BY created_at DESC;
-- SELECT nombre, stock FROM public.productos ORDER BY nombre;
-- IMPORTANTE: La RPC usa auth.uid() y debe probarse desde una sesión en la app,
-- no ejecutándola como postgres desde SQL Editor.

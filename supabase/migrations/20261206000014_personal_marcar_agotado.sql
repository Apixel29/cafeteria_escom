-- CafeterIA ESCOM v1.1 - Marcar y deshacer producto agotado desde un pedido,
-- guardando stock previo, recalculando total y actualizando al cliente en tiempo real.
-- Ejecutar desde Supabase SQL Editor una sola vez.
-- Reejecutable.

BEGIN;

-- 1. Columnas en pedido_detalles para estado agotado y respaldo del stock previo.
ALTER TABLE public.pedido_detalles
  ADD COLUMN IF NOT EXISTS agotado BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.pedido_detalles
  ADD COLUMN IF NOT EXISTS stock_previo_agotado INTEGER;

-- Eliminar firma previa de 1 argumento para evitar sobrecargas ambiguas.
DROP FUNCTION IF EXISTS public.personal_marcar_producto_agotado(UUID);

-- 2. RPC segura: guarda stock previo, marca el producto agotado en catalogo y en este pedido,
-- recalcula el total descontando productos agotados y actualiza pedidos (dispara Realtime).
CREATE OR REPLACE FUNCTION public.personal_marcar_producto_agotado(
  p_pedido_id UUID,
  p_producto_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_estado TEXT;
  v_nombre TEXT;
  v_stock_actual INTEGER;
  v_ya_agotado BOOLEAN;
  v_nuevo_total NUMERIC(10,2);
  v_activos INTEGER;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol IN ('trabajador', 'administrador')
  ) THEN
    RAISE EXCEPTION 'No tienes acceso para marcar productos agotados'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.estado INTO v_estado
  FROM public.pedidos p
  WHERE p.id = p_pedido_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_estado NOT IN ('pendiente', 'preparando', 'listo') THEN
    RAISE EXCEPTION 'Solo puedes marcar productos agotados en pedidos activos';
  END IF;

  SELECT d.agotado INTO v_ya_agotado
  FROM public.pedido_detalles d
  WHERE d.pedido_id = p_pedido_id
    AND d.producto_id = p_producto_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ese producto no forma parte de este pedido';
  END IF;

  IF v_ya_agotado THEN
    RAISE EXCEPTION 'Este producto ya fue marcado como agotado en el pedido';
  END IF;

  SELECT pr.nombre, pr.stock INTO v_nombre, v_stock_actual
  FROM public.productos pr
  WHERE pr.id = p_producto_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Producto no encontrado';
  END IF;

  -- Marcar agotado en el catalogo general.
  UPDATE public.productos
  SET stock = 0,
      disponible = FALSE,
      updated_at = now()
  WHERE id = p_producto_id;

  -- Guardar stock previo y marcar agotado el renglon en este pedido.
  UPDATE public.pedido_detalles
  SET agotado = TRUE,
      stock_previo_agotado = v_stock_actual
  WHERE pedido_id = p_pedido_id
    AND producto_id = p_producto_id;

  -- Recalcular total descontando productos agotados.
  SELECT
    coalesce(sum(CASE WHEN NOT d.agotado THEN d.subtotal ELSE 0 END), 0),
    count(*) FILTER (WHERE NOT d.agotado)
  INTO v_nuevo_total, v_activos
  FROM public.pedido_detalles d
  WHERE d.pedido_id = p_pedido_id;

  -- Actualizar pedidos dispara automaticamente el evento Realtime hacia el cliente.
  UPDATE public.pedidos
  SET total = v_nuevo_total,
      updated_at = now()
  WHERE id = p_pedido_id;

  RETURN jsonb_build_object(
    'nombre_producto', v_nombre,
    'nuevo_total', v_nuevo_total,
    'productos_activos', v_activos,
    'stock_previo', v_stock_actual
  );
END;
$$;

REVOKE ALL ON FUNCTION public.personal_marcar_producto_agotado(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_marcar_producto_agotado(UUID, UUID)
  TO authenticated;

-- 3. RPC segura: deshace el agotamiento de un producto en un pedido activo,
-- restaura el stock previo (sin sobrescribir stock mayor agregado manualmente),
-- reactiva disponible si stock > 0 y recalcula el total del pedido (dispara Realtime).
CREATE OR REPLACE FUNCTION public.personal_deshacer_producto_agotado(
  p_pedido_id UUID,
  p_producto_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_estado TEXT;
  v_nombre TEXT;
  v_stock_actual INTEGER;
  v_stock_previo INTEGER;
  v_stock_restaurado INTEGER;
  v_ya_agotado BOOLEAN;
  v_nuevo_total NUMERIC(10,2);
  v_activos INTEGER;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol IN ('trabajador', 'administrador')
  ) THEN
    RAISE EXCEPTION 'No tienes acceso para deshacer el agotamiento'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.estado INTO v_estado
  FROM public.pedidos p
  WHERE p.id = p_pedido_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_estado NOT IN ('pendiente', 'preparando', 'listo') THEN
    RAISE EXCEPTION 'Solo puedes deshacer agotamientos en pedidos activos';
  END IF;

  SELECT d.agotado, d.stock_previo_agotado
  INTO v_ya_agotado, v_stock_previo
  FROM public.pedido_detalles d
  WHERE d.pedido_id = p_pedido_id
    AND d.producto_id = p_producto_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ese producto no forma parte de este pedido';
  END IF;

  IF NOT v_ya_agotado THEN
    RAISE EXCEPTION 'Este producto no está marcado como agotado';
  END IF;

  SELECT pr.nombre, pr.stock INTO v_nombre, v_stock_actual
  FROM public.productos pr
  WHERE pr.id = p_producto_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Producto no encontrado';
  END IF;

  -- Restaurar al menos el stock previo sin pisar inventario mayor agregado por admin.
  v_stock_restaurado := greatest(coalesce(v_stock_actual, 0), coalesce(v_stock_previo, 0));

  UPDATE public.productos
  SET stock = v_stock_restaurado,
      disponible = CASE WHEN v_stock_restaurado > 0 THEN TRUE ELSE disponible END,
      updated_at = now()
  WHERE id = p_producto_id;

  -- Reactivar el renglon del pedido.
  UPDATE public.pedido_detalles
  SET agotado = FALSE,
      stock_previo_agotado = NULL
  WHERE pedido_id = p_pedido_id
    AND producto_id = p_producto_id;

  -- Recalcular total incluyendo de nuevo este producto.
  SELECT
    coalesce(sum(CASE WHEN NOT d.agotado THEN d.subtotal ELSE 0 END), 0),
    count(*) FILTER (WHERE NOT d.agotado)
  INTO v_nuevo_total, v_activos
  FROM public.pedido_detalles d
  WHERE d.pedido_id = p_pedido_id;

  UPDATE public.pedidos
  SET total = v_nuevo_total,
      updated_at = now()
  WHERE id = p_pedido_id;

  RETURN jsonb_build_object(
    'nombre_producto', v_nombre,
    'nuevo_total', v_nuevo_total,
    'productos_activos', v_activos,
    'stock_restaurado', v_stock_restaurado
  );
END;
$$;

REVOKE ALL ON FUNCTION public.personal_deshacer_producto_agotado(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_deshacer_producto_agotado(UUID, UUID)
  TO authenticated;

-- 4. Actualizar personal_actualizar_pedido:
--    - Impide avanzar estado si todos los productos quedaron agotados (obliga a cancelar).
--    - Al cancelar, solo devuelve stock de los productos que NO fueron marcados como agotados.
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
  v_activos INTEGER;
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

    SELECT count(*) FILTER (WHERE NOT d.agotado)
    INTO v_activos
    FROM public.pedido_detalles d
    WHERE d.pedido_id = p_pedido_id;

    IF v_activos = 0 THEN
      RAISE EXCEPTION 'Todos los productos de este pedido están agotados. Debes cancelar el pedido.';
    END IF;

    UPDATE public.pedidos
    SET estado = v_accion, updated_at = now()
    WHERE id = p_pedido_id;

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

    -- Devolver stock solo de los productos que NO quedaron agotados.
    FOR v_det IN
      SELECT d.producto_id, sum(d.cantidad)::INTEGER AS cantidad
      FROM public.pedido_detalles d
      WHERE d.pedido_id = p_pedido_id
        AND NOT d.agotado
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

REVOKE ALL ON FUNCTION public.personal_actualizar_pedido(UUID, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_actualizar_pedido(UUID, TEXT, TEXT)
  TO authenticated;

-- 5. Actualizar cliente_cancelar_pedido para no restaurar stock de productos agotados.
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

  FOR v_det IN
    SELECT d.producto_id, sum(d.cantidad)::INTEGER AS cantidad
    FROM public.pedido_detalles d
    WHERE d.pedido_id = p_pedido_id
      AND NOT d.agotado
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

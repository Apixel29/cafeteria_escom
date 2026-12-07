-- Ampliar un pedido pendiente sin crear otro pedido ni cambiar su QR.
BEGIN;

CREATE OR REPLACE FUNCTION public.cliente_ampliar_pedido(
  p_pedido_id UUID,
  p_items JSONB,
  p_pago_con NUMERIC DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_pedido RECORD;
  v_item RECORD;
  v_producto RECORD;
  v_detalle RECORD;
  v_total NUMERIC(10,2);
  v_pago NUMERIC(10,2);
  v_dia INTEGER := extract(isodow FROM now() AT TIME ZONE 'America/Mexico_City');
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles WHERE user_id = v_uid AND rol = 'cliente'
  ) THEN
    RAISE EXCEPTION 'Acceso no autorizado' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_pedido FROM public.pedidos
  WHERE id = p_pedido_id AND cliente_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado' USING ERRCODE = '42501';
  END IF;
  IF v_pedido.estado <> 'pendiente' THEN
    RAISE EXCEPTION 'Solo puedes agregar productos a un pedido pendiente';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Selecciona productos';
  END IF;
  IF jsonb_array_length(p_items) NOT BETWEEN 1 AND 20 THEN
    RAISE EXCEPTION 'Selecciona entre 1 y 20 productos';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_to_recordset(p_items) AS x(id UUID, cantidad INTEGER)
    WHERE x.id IS NULL OR x.cantidad IS NULL OR x.cantidad NOT BETWEEN 1 AND 20
  ) THEN
    RAISE EXCEPTION 'Producto o cantidad inválida';
  END IF;

  FOR v_item IN
    SELECT x.id, sum(x.cantidad)::INTEGER AS cantidad
    FROM jsonb_to_recordset(p_items) AS x(id UUID, cantidad INTEGER)
    GROUP BY x.id ORDER BY x.id
  LOOP
    SELECT p.id, p.nombre, p.precio, p.stock, p.disponible, p.dias_disponibles,
           c.activa AS categoria_activa
    INTO v_producto
    FROM public.productos p JOIN public.categorias c ON c.id = p.categoria_id
    WHERE p.id = v_item.id FOR UPDATE OF p;
    IF NOT FOUND OR NOT v_producto.disponible OR NOT v_producto.categoria_activa
       OR NOT (v_dia = ANY(v_producto.dias_disponibles)) OR v_producto.precio <= 0 THEN
      RAISE EXCEPTION 'Algún producto ya no está disponible hoy';
    END IF;
    IF v_item.cantidad > 20 OR v_producto.stock < v_item.cantidad THEN
      RAISE EXCEPTION 'Cantidad o existencias insuficientes de: %', v_producto.nombre;
    END IF;

    SELECT id, cantidad, precio_unitario, agotado INTO v_detalle
    FROM public.pedido_detalles
    WHERE pedido_id = p_pedido_id AND producto_id = v_item.id FOR UPDATE;
    IF FOUND THEN
      IF v_detalle.agotado THEN
        RAISE EXCEPTION 'El producto % está marcado como agotado en tu pedido', v_producto.nombre;
      END IF;
      IF v_detalle.precio_unitario <> v_producto.precio THEN
        RAISE EXCEPTION 'El precio de % cambió; no se puede ampliar ese renglón', v_producto.nombre;
      END IF;
      IF v_detalle.cantidad + v_item.cantidad > 100 THEN
        RAISE EXCEPTION 'Cantidad máxima excedida para %', v_producto.nombre;
      END IF;
      UPDATE public.pedido_detalles
      SET cantidad = cantidad + v_item.cantidad,
          subtotal = (cantidad + v_item.cantidad) * precio_unitario
      WHERE id = v_detalle.id;
    ELSE
      INSERT INTO public.pedido_detalles
        (pedido_id, producto_id, nombre_producto, cantidad, precio_unitario, subtotal)
      VALUES (p_pedido_id, v_item.id, v_producto.nombre, v_item.cantidad,
              v_producto.precio, v_producto.precio * v_item.cantidad);
    END IF;

    UPDATE public.productos SET stock = stock - v_item.cantidad WHERE id = v_item.id;
  END LOOP;

  SELECT coalesce(sum(subtotal) FILTER (WHERE NOT agotado), 0)
  INTO v_total FROM public.pedido_detalles WHERE pedido_id = p_pedido_id;

  v_pago := v_pedido.pago_con;
  IF v_pedido.tipo_entrega = 'salon' AND v_pedido.metodo_pago = 'efectivo' THEN
    IF p_pago_con::text IN ('NaN', 'Infinity', '-Infinity') THEN
      RAISE EXCEPTION 'Monto de efectivo inválido';
    END IF;
    v_pago := round(coalesce(p_pago_con, v_pago), 2);
    IF v_pago IS NULL OR v_pago <= 0 OR v_pago < v_total THEN
      RAISE EXCEPTION 'Indica un monto de efectivo suficiente para el nuevo total ($%)', v_total;
    END IF;
  END IF;

  UPDATE public.pedidos SET total = v_total, pago_con = v_pago, updated_at = now()
  WHERE id = p_pedido_id;
  RETURN v_total;
END;
$$;

REVOKE ALL ON FUNCTION public.cliente_ampliar_pedido(UUID, JSONB, NUMERIC)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cliente_ampliar_pedido(UUID, JSONB, NUMERIC)
  TO authenticated;
COMMIT;

-- CafeterIA ESCOM: historial privado de notificaciones de pedidos.
-- Ejecutar despues de las migraciones 01 a 19 (ampliar pedido).
BEGIN;

CREATE TABLE IF NOT EXISTS public.notificaciones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  usuario_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  pedido_id uuid NOT NULL REFERENCES public.pedidos(id) ON DELETE CASCADE,
  tipo text NOT NULL,
  titulo text NOT NULL,
  mensaje text NOT NULL,
  leida boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notificaciones_usuario_fecha
  ON public.notificaciones (usuario_id, created_at DESC);

ALTER TABLE public.notificaciones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.notificaciones FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.notificaciones TO authenticated;
GRANT UPDATE (leida) ON TABLE public.notificaciones TO authenticated;

DROP POLICY IF EXISTS notificaciones_select_own ON public.notificaciones;
CREATE POLICY notificaciones_select_own ON public.notificaciones
  FOR SELECT TO authenticated
  USING (
    usuario_id = (SELECT auth.uid())
    AND EXISTS (
      SELECT 1 FROM public.user_roles r
      WHERE r.user_id = (SELECT auth.uid())
        AND (tipo NOT IN ('nuevo_pedido', 'cancelacion_cliente', 'ampliacion_cliente')
             OR r.rol IN ('trabajador', 'administrador'))
    )
  );

DROP POLICY IF EXISTS notificaciones_update_own ON public.notificaciones;
CREATE POLICY notificaciones_update_own ON public.notificaciones
  FOR UPDATE TO authenticated
  USING (usuario_id = (SELECT auth.uid()))
  WITH CHECK (usuario_id = (SELECT auth.uid()));

-- Solo los disparadores del servidor crean notificaciones.
CREATE OR REPLACE FUNCTION public.notificar_evento_pedido()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_titulo text;
  v_mensaje text;
  v_ref text := left(NEW.id::text, 8);
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.notificaciones
      (usuario_id, pedido_id, tipo, titulo, mensaje)
    VALUES (NEW.cliente_id, NEW.id, 'recibido', 'Pedido recibido',
      'Tu pedido #' || v_ref || ' se registró correctamente.');

    INSERT INTO public.notificaciones
      (usuario_id, pedido_id, tipo, titulo, mensaje)
    SELECT r.user_id, NEW.id, 'nuevo_pedido', 'Nuevo pedido',
      'Se recibió el pedido #' || v_ref || '. Consulta la cola de pedidos.'
    FROM public.user_roles r
    WHERE r.rol IN ('trabajador', 'administrador');
    RETURN NEW;
  END IF;

  IF NEW.estado IS NOT DISTINCT FROM OLD.estado THEN
    RETURN NEW;
  END IF;

  CASE NEW.estado
    WHEN 'pendiente' THEN
      v_titulo := 'Pedido pendiente';
      v_mensaje := 'Tu pedido está nuevamente en espera.';
    WHEN 'preparando' THEN
      v_titulo := 'Pedido en preparación';
      v_mensaje := 'Estamos preparando tus alimentos.';
    WHEN 'listo' THEN
      v_titulo := '¡Tu pedido está listo!';
      v_mensaje := CASE WHEN NEW.tipo_entrega = 'pickup'
        THEN 'Ya puedes recogerlo en la cafetería.'
        ELSE 'Tu pedido está listo para entregarse en tu salón.' END;
    WHEN 'completado' THEN
      v_titulo := 'Pedido entregado';
      v_mensaje := '¡Gracias por comprar en CafeterIA ESCOM!';
    WHEN 'entregado' THEN
      v_titulo := 'Pedido entregado';
      v_mensaje := '¡Gracias por comprar en CafeterIA ESCOM!';
    WHEN 'cancelado' THEN
      v_titulo := 'Pedido cancelado';
      v_mensaje := 'Motivo: ' || coalesce(NEW.motivo_cancelacion, 'No especificado');
    ELSE
      RETURN NEW;
  END CASE;

  INSERT INTO public.notificaciones
    (usuario_id, pedido_id, tipo, titulo, mensaje)
  VALUES (NEW.cliente_id, NEW.id, NEW.estado, v_titulo,
    'Pedido #' || v_ref || ': ' || v_mensaje);

  IF NEW.estado = 'cancelado' AND auth.uid() = NEW.cliente_id THEN
    INSERT INTO public.notificaciones
      (usuario_id, pedido_id, tipo, titulo, mensaje)
    SELECT r.user_id, NEW.id, 'cancelacion_cliente', 'Pedido cancelado por el cliente',
      'El cliente canceló el pedido #' || v_ref || '.'
    FROM public.user_roles r
    WHERE r.rol IN ('trabajador', 'administrador');
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.notificar_producto_pedido()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_cliente uuid;
  v_ref text := left(NEW.pedido_id::text, 8);
BEGIN
  IF NEW.agotado IS NOT DISTINCT FROM OLD.agotado THEN
    RETURN NEW;
  END IF;

  SELECT p.cliente_id INTO v_cliente
  FROM public.pedidos p WHERE p.id = NEW.pedido_id;
  IF v_cliente IS NULL THEN RETURN NEW; END IF;

  INSERT INTO public.notificaciones
    (usuario_id, pedido_id, tipo, titulo, mensaje)
  VALUES (v_cliente, NEW.pedido_id,
    CASE WHEN NEW.agotado THEN 'agotado' ELSE 'disponible' END,
    CASE WHEN NEW.agotado THEN 'Producto agotado' ELSE 'Producto nuevamente disponible' END,
    'Pedido #' || v_ref || ': ' || NEW.nombre_producto ||
    CASE WHEN NEW.agotado THEN ' se agotó. Consulta el total actualizado de tu pedido.'
      ELSE ' vuelve a estar disponible en tu pedido. Consulta el total actualizado.' END);
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notificar_evento_pedido() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notificar_producto_pedido() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_notificar_evento_pedido ON public.pedidos;
CREATE TRIGGER trg_notificar_evento_pedido
  AFTER INSERT OR UPDATE OF estado ON public.pedidos
  FOR EACH ROW EXECUTE FUNCTION public.notificar_evento_pedido();

DROP TRIGGER IF EXISTS trg_notificar_producto_pedido ON public.pedido_detalles;
CREATE TRIGGER trg_notificar_producto_pedido
  AFTER UPDATE OF agotado ON public.pedido_detalles
  FOR EACH ROW EXECUTE FUNCTION public.notificar_producto_pedido();

ALTER TABLE public.notificaciones REPLICA IDENTITY FULL;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public' AND tablename = 'notificaciones'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notificaciones;
  END IF;
END;
$$;

-- Conserva la RPC de la migración 19 y añade avisos en la misma transacción.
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
  -- Un aviso por ampliación confirmada, no por cada renglón.
  INSERT INTO public.notificaciones
    (usuario_id, pedido_id, tipo, titulo, mensaje)
  VALUES (v_uid, p_pedido_id, 'pedido_ampliado', 'Productos agregados a tu pedido',
    'Pedido #' || left(p_pedido_id::text, 8) || ': nuevo total $' || v_total::text || ' MXN.');

  INSERT INTO public.notificaciones
    (usuario_id, pedido_id, tipo, titulo, mensaje)
  SELECT r.user_id, p_pedido_id, 'ampliacion_cliente', 'Un cliente amplió su pedido',
    'Pedido #' || left(p_pedido_id::text, 8) || ': nuevo total $' || v_total::text || ' MXN. Revisa los productos.'
  FROM public.user_roles r
  WHERE r.rol IN ('trabajador', 'administrador');

  RETURN v_total;
END;
$$;

REVOKE ALL ON FUNCTION public.cliente_ampliar_pedido(UUID, JSONB, NUMERIC)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cliente_ampliar_pedido(UUID, JSONB, NUMERIC)
  TO authenticated;

COMMIT;

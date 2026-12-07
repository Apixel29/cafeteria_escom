-- CafeterIA ESCOM v1.1 - Metodo de pago y cambio para entrega en salon
-- Ejecutar desde Supabase SQL Editor una sola vez.
-- Reejecutable: ADD COLUMN IF NOT EXISTS / DROP CONSTRAINT IF EXISTS / DROP FUNCTION IF EXISTS.
-- Metodos permitidos: efectivo, tarjeta, transferencia.
-- Si tipo_entrega = 'salon' y metodo_pago = 'efectivo', pago_con es obligatorio y >= total.

BEGIN;

ALTER TABLE public.pedidos
  ADD COLUMN IF NOT EXISTS metodo_pago TEXT NOT NULL DEFAULT 'efectivo';

ALTER TABLE public.pedidos
  DROP CONSTRAINT IF EXISTS pedidos_metodo_pago_valido;

ALTER TABLE public.pedidos
  ADD CONSTRAINT pedidos_metodo_pago_valido
  CHECK (metodo_pago IN ('efectivo', 'tarjeta', 'transferencia'));

ALTER TABLE public.pedidos
  ADD COLUMN IF NOT EXISTS pago_con NUMERIC(10,2);

ALTER TABLE public.pedidos
  DROP CONSTRAINT IF EXISTS pedidos_pago_con_valido;

ALTER TABLE public.pedidos
  ADD CONSTRAINT pedidos_pago_con_valido
  CHECK (pago_con IS NULL OR pago_con > 0);

-- Eliminar firma anterior de 3 argumentos para evitar sobrecarga ambigua en PostgREST.
DROP FUNCTION IF EXISTS public.crear_pedido(TEXT, TEXT, JSONB);

CREATE OR REPLACE FUNCTION public.crear_pedido(
  p_tipo_entrega TEXT,
  p_salon TEXT,
  p_items JSONB,
  p_metodo_pago TEXT DEFAULT 'efectivo',
  p_pago_con NUMERIC DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_cliente_id UUID := auth.uid();
  v_tipo TEXT := lower(btrim(coalesce(p_tipo_entrega, '')));
  v_salon TEXT := nullif(btrim(coalesce(p_salon, '')), '');
  v_metodo_pago TEXT := lower(btrim(coalesce(p_metodo_pago, 'efectivo')));
  v_pago_con NUMERIC(10,2);
  v_pedido_id UUID;
  v_item RECORD;
  v_producto RECORD;
  v_total NUMERIC(10,2) := 0;
  v_subtotal NUMERIC(10,2);
BEGIN
  IF v_cliente_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles r
    WHERE r.user_id = v_cliente_id AND r.rol = 'cliente'
  ) THEN
    RAISE EXCEPTION 'Acceso no autorizado para crear pedidos'
      USING ERRCODE = '42501';
  END IF;

  IF v_tipo NOT IN ('pickup', 'salon') THEN
    RAISE EXCEPTION 'Selecciona recoger en cafetería o entrega al salón';
  END IF;

  IF v_metodo_pago NOT IN ('efectivo', 'tarjeta', 'transferencia') THEN
    RAISE EXCEPTION 'Selecciona un método de pago válido (efectivo, tarjeta o transferencia)';
  END IF;

  IF v_tipo = 'pickup' THEN
    v_salon := NULL;
  ELSIF v_salon IS NULL OR v_salon !~ '^[1-4][0-2](0[1-9]|1[0-3])$' THEN
    RAISE EXCEPTION 'Salón no válido. Usa 4 dígitos de edificios 1000-4000, pisos 000-200 y salones 01-13 (ej. 2105).';
  END IF;

  IF v_tipo = 'salon' AND v_metodo_pago = 'efectivo' THEN
    IF p_pago_con IS NULL OR p_pago_con <= 0 THEN
      RAISE EXCEPTION 'Indica con cuánto efectivo pagarás para llevar tu cambio';
    END IF;
    v_pago_con := round(p_pago_con, 2);
  ELSE
    v_pago_con := NULL;
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) NOT BETWEEN 1 AND 20 THEN
    RAISE EXCEPTION 'El carrito debe contener entre 1 y 20 renglones';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_items) AS x(id UUID, cantidad INTEGER)
    WHERE x.id IS NULL OR x.cantidad IS NULL OR x.cantidad NOT BETWEEN 1 AND 20
  ) THEN
    RAISE EXCEPTION 'Producto o cantidad inválida';
  END IF;

  INSERT INTO public.pedidos (cliente_id, tipo_entrega, salon, metodo_pago, pago_con)
  VALUES (v_cliente_id, v_tipo, v_salon, v_metodo_pago, v_pago_con)
  RETURNING id INTO v_pedido_id;

  FOR v_item IN
    SELECT x.id, sum(x.cantidad)::INTEGER AS cantidad
    FROM jsonb_to_recordset(p_items) AS x(id UUID, cantidad INTEGER)
    GROUP BY x.id
    ORDER BY x.id
  LOOP
    IF v_item.cantidad > 100 THEN
      RAISE EXCEPTION 'Cantidad excesiva de un producto';
    END IF;

    SELECT id, nombre, precio, stock, disponible
    INTO v_producto
    FROM public.productos
    WHERE id = v_item.id
    FOR UPDATE;

    IF NOT FOUND OR NOT v_producto.disponible THEN
      RAISE EXCEPTION 'Algún producto ya no está disponible';
    END IF;

    IF v_producto.stock < v_item.cantidad THEN
      RAISE EXCEPTION 'No hay existencias suficientes de: %', v_producto.nombre;
    END IF;

    IF v_producto.precio <= 0 THEN
      RAISE EXCEPTION 'Precio inválido para: %', v_producto.nombre;
    END IF;

    v_subtotal := v_producto.precio * v_item.cantidad;
    v_total := v_total + v_subtotal;

    UPDATE public.productos
      SET stock = stock - v_item.cantidad
      WHERE id = v_producto.id;

    INSERT INTO public.pedido_detalles (
      pedido_id, producto_id, nombre_producto, cantidad, precio_unitario, subtotal
    ) VALUES (
      v_pedido_id, v_producto.id, v_producto.nombre,
      v_item.cantidad, v_producto.precio, v_subtotal
    );
  END LOOP;

  IF v_tipo = 'salon' AND v_metodo_pago = 'efectivo' AND v_pago_con < v_total THEN
    RAISE EXCEPTION 'El monto con el que pagarás ($%) debe ser mayor o igual al total ($%)',
      v_pago_con, v_total;
  END IF;

  UPDATE public.pedidos
  SET total = v_total
  WHERE id = v_pedido_id;

  RETURN v_pedido_id;
END;
$$;

REVOKE ALL ON FUNCTION public.crear_pedido(TEXT, TEXT, JSONB, TEXT, NUMERIC)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.crear_pedido(TEXT, TEXT, JSONB, TEXT, NUMERIC)
  TO authenticated;

COMMIT;

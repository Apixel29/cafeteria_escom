-- CafeterIA ESCOM v1.1
-- PASO 22: Pedidos reales y seguro de stock.
-- Requiere la migracion anterior que creo public.productos y public.user_roles.
-- Este archivo es reejecutable en el esquema esperado: crea tablas si no existen,
-- recrea sus politicas y define una funcion para crear pedidos.
-- No crea pedidos ficticios y no altera las cuentas.

BEGIN;

CREATE TABLE IF NOT EXISTS public.pedidos (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  cliente_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  tipo_entrega TEXT NOT NULL CHECK (tipo_entrega IN ('pickup', 'salon')),
  salon TEXT,
  estado TEXT NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente', 'listo', 'completado', 'cancelado')),
  motivo_cancelacion TEXT,
  total NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (total >= 0),
  codigo_entrega UUID NOT NULL DEFAULT gen_random_uuid() UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT pedidos_ubicacion_valida CHECK (
    (tipo_entrega = 'pickup' AND salon IS NULL)
    OR
    (tipo_entrega = 'salon' AND salon IS NOT NULL
      AND length(btrim(salon)) BETWEEN 2 AND 80)
  ),
  CONSTRAINT pedidos_cancelacion_justificada CHECK (
    (estado = 'cancelado' AND motivo_cancelacion IS NOT NULL
      AND length(btrim(motivo_cancelacion)) >= 5)
    OR (estado <> 'cancelado' AND motivo_cancelacion IS NULL)
  )
);

CREATE TABLE IF NOT EXISTS public.pedido_detalles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pedido_id UUID NOT NULL REFERENCES public.pedidos(id) ON DELETE RESTRICT,
  producto_id UUID NOT NULL REFERENCES public.productos(id) ON DELETE RESTRICT,
  nombre_producto TEXT NOT NULL,
  cantidad INTEGER NOT NULL CHECK (cantidad > 0),
  precio_unitario NUMERIC(10,2) NOT NULL CHECK (precio_unitario >= 0),
  subtotal NUMERIC(10,2) NOT NULL CHECK (subtotal >= 0),
  CONSTRAINT detalle_producto_unico UNIQUE (pedido_id, producto_id)
);

CREATE INDEX IF NOT EXISTS idx_pedidos_cliente_fecha
  ON public.pedidos (cliente_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_pedidos_estado_fecha
  ON public.pedidos (estado, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_pedido_detalles_pedido_id
  ON public.pedido_detalles (pedido_id);

-- El cliente solo lee sus pedidos. El personal consulta los pedidos
-- para su futura pantalla de preparacion y entrega.
ALTER TABLE public.pedidos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pedido_detalles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.pedidos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.pedido_detalles FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.pedidos TO authenticated;
GRANT SELECT ON TABLE public.pedido_detalles TO authenticated;

DROP POLICY IF EXISTS pedidos_consultar ON public.pedidos;
CREATE POLICY pedidos_consultar ON public.pedidos
  FOR SELECT TO authenticated
  USING (
    cliente_id = (SELECT auth.uid())
    OR (SELECT public.es_personal_cafeteria())
  );

DROP POLICY IF EXISTS pedido_detalles_consultar ON public.pedido_detalles;
CREATE POLICY pedido_detalles_consultar ON public.pedido_detalles
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.pedidos p
      WHERE p.id = pedido_id
        AND (p.cliente_id = (SELECT auth.uid())
             OR (SELECT public.es_personal_cafeteria()))
    )
  );

-- El cliente no puede poner precios, stock ni estado directamente.
-- Todo se realiza en una sola transaccion de PostgreSQL por RPC.
CREATE OR REPLACE FUNCTION public.crear_pedido(
  p_tipo_entrega TEXT,
  p_salon TEXT,
  p_items JSONB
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

  IF v_tipo = 'pickup' THEN
    v_salon := NULL;
  ELSIF v_salon IS NULL OR length(v_salon) NOT BETWEEN 2 AND 80 THEN
    RAISE EXCEPTION 'Escribe el salón de entrega (2 a 80 caracteres)';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) NOT BETWEEN 1 AND 20 THEN
    RAISE EXCEPTION 'El carrito debe contener entre 1 y 20 renglones';
  END IF;

  -- Rechazar cantidades mal formadas; la app manda [{id: uuid, cantidad: 2}].
  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_items) AS x(id UUID, cantidad INTEGER)
    WHERE x.id IS NULL OR x.cantidad IS NULL OR x.cantidad NOT BETWEEN 1 AND 20
  ) THEN
    RAISE EXCEPTION 'Producto o cantidad inválida';
  END IF;

  INSERT INTO public.pedidos (cliente_id, tipo_entrega, salon)
  VALUES (v_cliente_id, v_tipo, v_salon)
  RETURNING id INTO v_pedido_id;

  -- Consolidar productos repetidos y bloquearlos en orden estable.
  -- El bloqueo FOR UPDATE evita sobreventa si dos clientes compran al mismo tiempo.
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

  UPDATE public.pedidos
  SET total = v_total
  WHERE id = v_pedido_id;

  RETURN v_pedido_id;
END;
$$;

REVOKE ALL ON FUNCTION public.crear_pedido(TEXT, TEXT, JSONB)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.crear_pedido(TEXT, TEXT, JSONB)
  TO authenticated;

COMMIT;

-- VERIFICACION (aparte, luego de ejecutar):
-- SELECT table_name FROM information_schema.tables
-- WHERE table_schema='public' AND table_name IN ('pedidos','pedido_detalles');
--
-- No invoques public.crear_pedido() en el SQL Editor con rol postgres:
-- requiere una sesion autentica y un carrito de la app.

-- CafeterIA ESCOM v1.1 - Confirmación segura de entregas mediante QR
-- Ejecutar en Supabase SQL Editor como propietario del proyecto.
-- Requiere la migración previa de pedidos y los tres roles configurados.
-- NO altera pedidos existentes ni cambia existencias.
BEGIN;

-- Token de entrega independiente del ID del pedido y del UID del cliente.
-- Se evita usar pedidos.codigo_entrega porque el personal tiene SELECT
-- de public.pedidos y podría leerlo sin escanear.
CREATE TABLE IF NOT EXISTS public.pedido_entrega_codigos (
  pedido_id UUID PRIMARY KEY REFERENCES public.pedidos(id) ON DELETE CASCADE,
  codigo UUID NOT NULL DEFAULT gen_random_uuid() UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.pedido_entrega_codigos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.pedido_entrega_codigos
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.pedido_entrega_codigos TO authenticated;

DROP POLICY IF EXISTS ver_codigo_solo_cliente ON public.pedido_entrega_codigos;
CREATE POLICY ver_codigo_solo_cliente
ON public.pedido_entrega_codigos
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.pedidos p
    WHERE p.id = pedido_id
      AND p.cliente_id = (SELECT auth.uid())
  )
);

-- Crear automáticamente el token cuando nazca un pedido nuevo.
CREATE OR REPLACE FUNCTION public.crear_codigo_qr_pedido()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.pedido_entrega_codigos (pedido_id) VALUES (NEW.id)
  ON CONFLICT (pedido_id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_pedido_crear_codigo_qr ON public.pedidos;
CREATE TRIGGER on_pedido_crear_codigo_qr
AFTER INSERT ON public.pedidos
FOR EACH ROW EXECUTE FUNCTION public.crear_codigo_qr_pedido();

REVOKE ALL ON FUNCTION public.crear_codigo_qr_pedido()
  FROM PUBLIC, anon, authenticated;

-- Los pedidos anteriores (incluido el café del salón 3002) reciben código.
INSERT INTO public.pedido_entrega_codigos (pedido_id)
SELECT p.id FROM public.pedidos p
ON CONFLICT (pedido_id) DO NOTHING;

-- Solo personal autorizado confirma un QR de pedido LISTO.
-- Bloquea el token, cambia el estado y lo invalida en una transacción.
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

  -- Se bloquea la fila del token para impedir doble confirmación.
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
  SET estado = 'completado', updated_at = now()
  WHERE id = v_pedido_id;

  -- Invalidar QR original para que jamás se reutilice.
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

COMMIT;

-- Verificación opcional de metadatos (sin mostrar códigos secretos):
-- SELECT count(*) AS pedidos_con_qr FROM public.pedido_entrega_codigos;
-- No invoques la RPC desde SQL Editor como postgres: debe usarse con sesión real.

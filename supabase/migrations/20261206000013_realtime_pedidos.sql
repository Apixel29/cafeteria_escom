-- CafeterIA ESCOM v1.1 - Habilitar Supabase Realtime para actualizacion en vivo de pedidos
-- Ejecutar desde Supabase SQL Editor una sola vez.
-- Reejecutable.

BEGIN;

-- Garantiza que los eventos UPDATE incluyan todas las columnas para filtros RLS y cliente_id.
ALTER TABLE public.pedidos REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'pedidos'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.pedidos;
  END IF;
END;
$$;

COMMIT;

-- CafeterIA ESCOM v1.1 - Dias especificos de disponibilidad por producto
-- Ejecutar desde Supabase SQL Editor una sola vez.
-- Reejecutable: ADD COLUMN IF NOT EXISTS / DROP CONSTRAINT IF EXISTS.
-- Convencion ISO-8601 (igual que DateTime.weekday en Dart):
--   1 = Lunes, 2 = Martes, 3 = Miercoles, 4 = Jueves, 5 = Viernes.
-- Todos los productos actuales quedan disponibles los 5 dias (L-V).

BEGIN;

ALTER TABLE public.productos
  ADD COLUMN IF NOT EXISTS dias_disponibles SMALLINT[] NOT NULL
    DEFAULT ARRAY[1,2,3,4,5]::SMALLINT[];

ALTER TABLE public.productos
  DROP CONSTRAINT IF EXISTS productos_dias_disponibles_validos;

ALTER TABLE public.productos
  ADD CONSTRAINT productos_dias_disponibles_validos CHECK (
    cardinality(dias_disponibles) >= 1
    AND dias_disponibles <@ ARRAY[1,2,3,4,5]::SMALLINT[]
  );

CREATE INDEX IF NOT EXISTS idx_productos_dias_disponibles
  ON public.productos USING GIN (dias_disponibles);

COMMIT;

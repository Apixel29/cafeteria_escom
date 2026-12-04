-- CafeterIA ESCOM v1.1 - Catalogo y existencias
-- Ejecutar desde Supabase SQL Editor una sola vez.
-- Reejecutable: CREATE IF NOT EXISTS / DROP POLICY IF EXISTS / ON CONFLICT.
-- No modifica auth.users, profiles ni user_roles.

-- Una funcion de comprobacion que no depende de datos editables por el cliente.
CREATE OR REPLACE FUNCTION public.es_admin_cafeteria()
RETURNS BOOLEAN
LANGUAGE SQL STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles r
    WHERE r.user_id = (SELECT auth.uid())
      AND r.rol = 'administrador'
  );
$$;

CREATE OR REPLACE FUNCTION public.es_personal_cafeteria()
RETURNS BOOLEAN
LANGUAGE SQL STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles r
    WHERE r.user_id = (SELECT auth.uid())
      AND r.rol IN ('trabajador', 'administrador')
  );
$$;

REVOKE ALL ON FUNCTION public.es_admin_cafeteria() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.es_personal_cafeteria() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.es_admin_cafeteria() TO authenticated;
GRANT EXECUTE ON FUNCTION public.es_personal_cafeteria() TO authenticated;

CREATE TABLE IF NOT EXISTS public.categorias (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  nombre TEXT NOT NULL CHECK (char_length(btrim(nombre)) >= 2),
  icono TEXT NOT NULL DEFAULT '🍽️',
  orden INTEGER NOT NULL DEFAULT 0,
  activa BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.productos (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  categoria_id UUID NOT NULL REFERENCES public.categorias(id),
  nombre TEXT NOT NULL CHECK (char_length(btrim(nombre)) >= 2),
  descripcion TEXT NOT NULL DEFAULT '',
  precio NUMERIC(10,2) NOT NULL CHECK (precio >= 0),
  stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
  disponible BOOLEAN NOT NULL DEFAULT TRUE,
  imagen_url TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_productos_categoria_id ON public.productos(categoria_id);
CREATE INDEX IF NOT EXISTS idx_productos_disponible ON public.productos(disponible);

-- Mantener fecha de actualizacion cuando cambie producto.
CREATE OR REPLACE FUNCTION public.actualizar_fecha_producto()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_producto_updated_at ON public.productos;
CREATE TRIGGER on_producto_updated_at
BEFORE UPDATE ON public.productos
FOR EACH ROW EXECUTE FUNCTION public.actualizar_fecha_producto();

ALTER TABLE public.categorias ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.productos ENABLE ROW LEVEL SECURITY;

-- No confiar en permisos automaticos de tablas public.
REVOKE ALL ON TABLE public.categorias FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.productos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.categorias TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.productos TO authenticated;

-- Cualquier cuenta autenticada consulta el menu visible;
-- personal y administracion pueden consultar tambien los ocultos.
DROP POLICY IF EXISTS categorias_consultar ON public.categorias;
CREATE POLICY categorias_consultar ON public.categorias
  FOR SELECT TO authenticated
  USING (activa OR (SELECT public.es_personal_cafeteria()));

DROP POLICY IF EXISTS productos_consultar ON public.productos;
CREATE POLICY productos_consultar ON public.productos
  FOR SELECT TO authenticated
  USING (disponible OR (SELECT public.es_personal_cafeteria()));

-- Solo administrador puede crear o modificar catalogo / inventario.
DROP POLICY IF EXISTS categorias_agregar ON public.categorias;
CREATE POLICY categorias_agregar ON public.categorias
  FOR INSERT TO authenticated WITH CHECK ((SELECT public.es_admin_cafeteria()));

DROP POLICY IF EXISTS categorias_editar ON public.categorias;
CREATE POLICY categorias_editar ON public.categorias
  FOR UPDATE TO authenticated
  USING ((SELECT public.es_admin_cafeteria()))
  WITH CHECK ((SELECT public.es_admin_cafeteria()));

DROP POLICY IF EXISTS categorias_eliminar ON public.categorias;
CREATE POLICY categorias_eliminar ON public.categorias
  FOR DELETE TO authenticated
  USING ((SELECT public.es_admin_cafeteria()));

DROP POLICY IF EXISTS productos_agregar ON public.productos;
CREATE POLICY productos_agregar ON public.productos
  FOR INSERT TO authenticated WITH CHECK ((SELECT public.es_admin_cafeteria()));

DROP POLICY IF EXISTS productos_editar ON public.productos;
CREATE POLICY productos_editar ON public.productos
  FOR UPDATE TO authenticated
  USING ((SELECT public.es_admin_cafeteria()))
  WITH CHECK ((SELECT public.es_admin_cafeteria()));

DROP POLICY IF EXISTS productos_eliminar ON public.productos;
CREATE POLICY productos_eliminar ON public.productos
  FOR DELETE TO authenticated
  USING ((SELECT public.es_admin_cafeteria()));

-- Categorias iniciales. No se crean productos ficticios.
INSERT INTO public.categorias(slug, nombre, icono, orden)
VALUES
  ('desayunos', 'Desayunos', '🍳', 1),
  ('comidas', 'Comidas corridas', '🍛', 2),
  ('bebidas', 'Bebidas', '🥤', 3),
  ('postres', 'Postres', '🧁', 4)
ON CONFLICT (slug) DO NOTHING;

-- Comprobar (en SQL Editor, fuera de la app):
-- SELECT nombre FROM public.categorias ORDER BY orden;

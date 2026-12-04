-- CafeterIA ESCOM v1.1 — perfiles y permisos iniciales.
-- Reconstruido desde la configuración utilizada en Supabase SQL Editor.
-- Validar contra el esquema real antes de aplicar en una base NUEVA.
-- Nunca insertar correos, contraseñas o usuarios reales en migraciones.

BEGIN;

CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nombre TEXT NOT NULL CHECK (char_length(btrim(nombre)) >= 2),
  apellidos TEXT NOT NULL CHECK (char_length(btrim(apellidos)) >= 2),
  avatar_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.user_roles (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  rol TEXT NOT NULL DEFAULT 'cliente'
    CHECK (rol IN ('cliente', 'trabajador', 'administrador')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Garantiza como máximo un administrador. Su designación es una operación manual
-- y controlada fuera del repositorio; no se codifica ninguna cuenta en este SQL.
CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_administrador
  ON public.user_roles (rol)
  WHERE rol = 'administrador';

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.profiles FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.user_roles FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.profiles TO authenticated;
GRANT INSERT (id, nombre, apellidos, avatar_url)
  ON public.profiles TO authenticated;
GRANT UPDATE (nombre, apellidos, avatar_url)
  ON public.profiles TO authenticated;

DROP POLICY IF EXISTS profiles_select_own ON public.profiles;
CREATE POLICY profiles_select_own ON public.profiles
  FOR SELECT TO authenticated USING (id = (SELECT auth.uid()));

DROP POLICY IF EXISTS profiles_insert_own ON public.profiles;
CREATE POLICY profiles_insert_own ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (id = (SELECT auth.uid()));

DROP POLICY IF EXISTS profiles_update_own ON public.profiles;
CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE TO authenticated
  USING (id = (SELECT auth.uid()))
  WITH CHECK (id = (SELECT auth.uid()));

GRANT SELECT ON TABLE public.user_roles TO authenticated;
DROP POLICY IF EXISTS user_roles_select_own ON public.user_roles;
CREATE POLICY user_roles_select_own ON public.user_roles
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));

-- El rol nuevo siempre será cliente; nunca se toma de metadatos editables.
CREATE OR REPLACE FUNCTION public.asignar_rol_cliente()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO public.user_roles (user_id, rol)
  VALUES (NEW.id, 'cliente')
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_role ON auth.users;
CREATE TRIGGER on_auth_user_created_role
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.asignar_rol_cliente();

-- Si Google u otro proveedor no facilita nombres suficientes, se deja el
-- perfil pendiente de completar en la app, sin bloquear la creación del usuario.
CREATE OR REPLACE FUNCTION public.crear_perfil_usuario()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_nombre TEXT := nullif(btrim(coalesce(
    NEW.raw_user_meta_data ->> 'nombre',
    NEW.raw_user_meta_data ->> 'given_name', '')), '');
  v_apellidos TEXT := nullif(btrim(coalesce(
    NEW.raw_user_meta_data ->> 'apellidos',
    NEW.raw_user_meta_data ->> 'family_name', '')), '');
BEGIN
  IF char_length(coalesce(v_nombre, '')) >= 2
     AND char_length(coalesce(v_apellidos, '')) >= 2 THEN
    INSERT INTO public.profiles (id, nombre, apellidos)
    VALUES (NEW.id, v_nombre, v_apellidos)
    ON CONFLICT (id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_profile ON auth.users;
CREATE TRIGGER on_auth_user_created_profile
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.crear_perfil_usuario();

REVOKE ALL ON FUNCTION public.asignar_rol_cliente() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.crear_perfil_usuario() FROM PUBLIC, anon, authenticated;

COMMIT;

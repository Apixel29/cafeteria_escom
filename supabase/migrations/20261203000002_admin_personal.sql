-- CafeterIA ESCOM v1.1 — funciones administrativas.
-- Reconstruido a partir de las consultas probadas en SQL Editor.
-- Evitar incluir IDs o direcciones reales en el repositorio.

BEGIN;

CREATE OR REPLACE FUNCTION public.admin_listar_usuarios()
RETURNS TABLE (
  usuario_id UUID,
  nombre TEXT,
  apellidos TEXT,
  correo TEXT,
  fecha_registro TIMESTAMPTZ
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles r
    WHERE r.user_id = auth.uid() AND r.rol = 'administrador'
  ) THEN
    RAISE EXCEPTION 'Acceso no autorizado' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT u.id,
         coalesce(p.nombre, '')::TEXT,
         coalesce(p.apellidos, '')::TEXT,
         coalesce(u.email, '')::TEXT,
         u.created_at
  FROM auth.users u
  LEFT JOIN public.profiles p ON p.id = u.id
  WHERE u.is_anonymous = FALSE
  ORDER BY u.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_listar_usuarios()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_listar_usuarios()
  TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_configurar_personal(
  p_usuario_id UUID,
  p_habilitar BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = auth.uid() AND rol = 'administrador'
  ) THEN
    RAISE EXCEPTION 'Acceso no autorizado' USING ERRCODE = '42501';
  END IF;

  IF p_usuario_id = auth.uid() THEN
    RAISE EXCEPTION 'No puedes modificar esta cuenta';
  END IF;

  UPDATE public.user_roles
  SET rol = CASE WHEN p_habilitar THEN 'trabajador' ELSE 'cliente' END
  WHERE user_id = p_usuario_id AND rol IN ('cliente','trabajador');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cuenta inexistente o protegida';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_configurar_personal(UUID, BOOLEAN)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_configurar_personal(UUID, BOOLEAN)
  TO authenticated;

COMMIT;

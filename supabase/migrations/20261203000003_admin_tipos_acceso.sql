-- CafeterIA ESCOM v1.1: lista administrativa con etiquetas de acceso.
-- Conserva admin_listar_usuarios() para no romper clientes existentes.
-- Solo administradores autenticados reciben la lista.
CREATE OR REPLACE FUNCTION public.admin_listar_usuarios_detalle()
RETURNS TABLE (
  usuario_id UUID,
  nombre TEXT,
  apellidos TEXT,
  correo TEXT,
  fecha_registro TIMESTAMPTZ,
  tipo_acceso TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.user_roles r
    WHERE r.user_id = auth.uid()
      AND r.rol = 'administrador'
  ) THEN
    RAISE EXCEPTION 'Acceso no autorizado'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    u.id,
    COALESCE(p.nombre, '')::TEXT,
    COALESCE(p.apellidos, '')::TEXT,
    COALESCE(u.email, '')::TEXT,
    u.created_at,
    CASE
      WHEN r.rol = 'cliente' THEN 'Cliente'
      WHEN r.rol = 'trabajador' THEN 'Personal'
      WHEN r.rol = 'administrador' THEN 'Cuenta protegida'
      ELSE 'Sin acceso definido'
    END::TEXT
  FROM auth.users u
  LEFT JOIN public.profiles p ON p.id = u.id
  LEFT JOIN public.user_roles r ON r.user_id = u.id
  WHERE u.is_anonymous = FALSE
  ORDER BY u.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_listar_usuarios_detalle()
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_listar_usuarios_detalle()
  TO authenticated;

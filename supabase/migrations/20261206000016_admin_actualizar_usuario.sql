BEGIN;

CREATE OR REPLACE FUNCTION public.admin_actualizar_usuario(
    p_usuario_id UUID,
    p_nombre TEXT,
    p_apellidos TEXT,
    p_rol TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN

    -- Validar los roles permitidos.
    IF p_rol IS NULL
       OR p_rol NOT IN ('cliente', 'trabajador')
    THEN
        RAISE EXCEPTION 'Tipo de cuenta no válido';
    END IF;

    -- Actualizar los datos personales.
    PERFORM public.admin_editar_perfil(
        p_usuario_id,
        p_nombre,
        p_apellidos
    );

    -- Actualizar el tipo de cuenta.
    PERFORM public.admin_configurar_personal(
        p_usuario_id,
        p_rol = 'trabajador'
    );

END;
$$;

REVOKE ALL ON FUNCTION public.admin_actualizar_usuario(
    UUID, TEXT, TEXT, TEXT
)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.admin_actualizar_usuario(
    UUID, TEXT, TEXT, TEXT
)
TO authenticated;

COMMIT;
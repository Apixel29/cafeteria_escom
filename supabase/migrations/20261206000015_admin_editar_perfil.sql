BEGIN;

CREATE OR REPLACE FUNCTION public.admin_editar_perfil(
    p_usuario_id UUID,
    p_nombre TEXT,
    p_apellidos TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN

    -- Comprobar que quien realiza la operación
    -- sea el administrador.
    IF auth.uid() IS NULL OR NOT EXISTS (
        SELECT 1
        FROM public.user_roles
        WHERE user_id = auth.uid()
          AND rol = 'administrador'
    ) THEN
        RAISE EXCEPTION 'Acceso no autorizado'
            USING ERRCODE = '42501';
    END IF;

    -- Proteger la cuenta administrativa.
    IF p_usuario_id = auth.uid() THEN
        RAISE EXCEPTION 'Cuenta protegida';
    END IF;

    -- Validar que la cuenta sea cliente o trabajador.
    PERFORM 1
    FROM public.user_roles
    WHERE user_id = p_usuario_id
      AND rol IN ('cliente', 'trabajador')
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cuenta inexistente o protegida';
    END IF;

    -- Validar nombres y apellidos.
    IF char_length(btrim(coalesce(p_nombre, ''))) < 2
       OR char_length(btrim(coalesce(p_apellidos, ''))) < 2
    THEN
        RAISE EXCEPTION 'Nombre y apellidos no válidos';
    END IF;

    -- Actualizar el perfil o crearlo si está incompleto.
    INSERT INTO public.profiles (
        id,
        nombre,
        apellidos
    )
    VALUES (
        p_usuario_id,
        btrim(p_nombre),
        btrim(p_apellidos)
    )
    ON CONFLICT (id)
    DO UPDATE SET
        nombre = EXCLUDED.nombre,
        apellidos = EXCLUDED.apellidos;

END;
$$;

REVOKE ALL ON FUNCTION public.admin_editar_perfil(
    UUID, TEXT, TEXT
)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.admin_editar_perfil(
    UUID, TEXT, TEXT
)
TO authenticated;

COMMIT;
BEGIN;

CREATE OR REPLACE FUNCTION public.admin_verificar_eliminacion(
    p_usuario_id UUID
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN

    -- Comprobar que el solicitante sea administrador.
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
        RETURN 'cuenta_protegida';
    END IF;

    -- Comprobar que el usuario exista.
    IF NOT EXISTS (
        SELECT 1
        FROM auth.users
        WHERE id = p_usuario_id
    ) THEN
        RETURN 'usuario_inexistente';
    END IF;

    -- Solo permitir clientes y trabajadores.
    IF NOT EXISTS (
        SELECT 1
        FROM public.user_roles
        WHERE user_id = p_usuario_id
          AND rol IN ('cliente', 'trabajador')
    ) THEN
        RETURN 'cuenta_protegida';
    END IF;

    -- Proteger el historial de pedidos.
    IF EXISTS (
        SELECT 1
        FROM public.pedidos
        WHERE cliente_id = p_usuario_id
    ) THEN
        RETURN 'tiene_pedidos';
    END IF;

    -- Comprobar archivos asociados.
    IF EXISTS (
        SELECT 1
        FROM storage.objects
        WHERE owner_id = p_usuario_id::TEXT
    ) THEN
        RETURN 'tiene_archivos';
    END IF;

    RETURN 'permitido';

END;
$$;

REVOKE ALL ON FUNCTION public.admin_verificar_eliminacion(
    UUID
)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.admin_verificar_eliminacion(
    UUID
)
TO authenticated;

COMMIT;
    BEGIN;

-- Impedir consultas de productos sin un rol vigente.
CREATE POLICY productos_requieren_cuenta_vigente
ON public.productos
AS RESTRICTIVE
FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.user_roles r
        WHERE r.user_id = (SELECT auth.uid())
    )
);

-- Impedir consultas de categorías sin un rol vigente.
CREATE POLICY categorias_requieren_cuenta_vigente
ON public.categorias
AS RESTRICTIVE
FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.user_roles r
        WHERE r.user_id = (SELECT auth.uid())
    )
);

COMMIT;
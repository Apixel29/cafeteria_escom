
-- CafeterIA ESCOM v1.1
-- Permisos para completar y editar perfiles.
--
-- Requiere las tablas y políticas RLS de la
-- migración 20261203000001_perfiles_roles.sql.
--
-- No modifica usuarios, roles ni contraseñas.
-- Se ejecuta después de las migraciones anteriores.

BEGIN;

GRANT INSERT (
    id,
    nombre,
    apellidos,
    avatar_url
)
ON TABLE public.profiles
TO authenticated;

GRANT UPDATE (
    nombre,
    apellidos,
    avatar_url
)
ON TABLE public.profiles
TO authenticated;

COMMIT;

-- Fotografías públicas por URL; escritura restringida por RLS.
BEGIN;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS fecha_nacimiento date;
GRANT UPDATE (fecha_nacimiento) ON public.profiles TO authenticated;
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('fotos-productos','fotos-productos',true,5242880,ARRAY['image/jpeg','image/png','image/webp']),
       ('fotos-perfiles','fotos-perfiles',true,5242880,ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT (id) DO UPDATE SET public=excluded.public,
  file_size_limit=excluded.file_size_limit, allowed_mime_types=excluded.allowed_mime_types;
DROP POLICY IF EXISTS cafeteria_fotos_insert ON storage.objects;
CREATE POLICY cafeteria_fotos_insert ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  (storage.foldername(name))[1] = (SELECT auth.uid())::text AND
  ((bucket_id = 'fotos-productos' AND (SELECT public.es_admin_cafeteria())) OR
   (bucket_id = 'fotos-perfiles' AND EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = (SELECT auth.uid()))))
);
-- Las políticas restrictivas impiden que una política genérica existente permita escribir en estos buckets.
DROP POLICY IF EXISTS cafeteria_fotos_guard_insert ON storage.objects;
CREATE POLICY cafeteria_fotos_guard_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (bucket_id NOT IN ('fotos-productos','fotos-perfiles') OR (
  (storage.foldername(name))[1] = (SELECT auth.uid())::text AND
  ((bucket_id = 'fotos-productos' AND (SELECT public.es_admin_cafeteria())) OR
   (bucket_id = 'fotos-perfiles' AND EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = (SELECT auth.uid()))))));
DROP POLICY IF EXISTS cafeteria_fotos_guard_update ON storage.objects;
CREATE POLICY cafeteria_fotos_guard_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO authenticated
USING (bucket_id NOT IN ('fotos-productos','fotos-perfiles'))
WITH CHECK (bucket_id NOT IN ('fotos-productos','fotos-perfiles'));
DROP POLICY IF EXISTS cafeteria_fotos_guard_delete ON storage.objects;
CREATE POLICY cafeteria_fotos_guard_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO authenticated
USING (bucket_id NOT IN ('fotos-productos','fotos-perfiles') OR
  (bucket_id = 'fotos-perfiles' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text));
DROP POLICY IF EXISTS cafeteria_avatar_select ON storage.objects;
CREATE POLICY cafeteria_avatar_select ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'fotos-perfiles' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);
DROP POLICY IF EXISTS cafeteria_avatar_delete ON storage.objects;
CREATE POLICY cafeteria_avatar_delete ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'fotos-perfiles' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);
DROP POLICY IF EXISTS cafeteria_fotos_anon_insert ON storage.objects;
CREATE POLICY cafeteria_fotos_anon_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon
WITH CHECK (bucket_id NOT IN ('fotos-productos','fotos-perfiles'));
DROP POLICY IF EXISTS cafeteria_fotos_anon_update ON storage.objects;
CREATE POLICY cafeteria_fotos_anon_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon
USING (bucket_id NOT IN ('fotos-productos','fotos-perfiles')) WITH CHECK (bucket_id NOT IN ('fotos-productos','fotos-perfiles'));
DROP POLICY IF EXISTS cafeteria_fotos_anon_delete ON storage.objects;
CREATE POLICY cafeteria_fotos_anon_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO anon
USING (bucket_id NOT IN ('fotos-productos','fotos-perfiles'));
COMMIT;

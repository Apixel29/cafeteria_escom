# Supabase — Migraciones de CafeterIA ESCOM v1.1

Este directorio registra en Git los cambios del **esquema** de PostgreSQL que utiliza la aplicación Flutter.

## Advertencia importante

- **NO ejecutes de nuevo estos scripts en `cafeteria-escom-dev` ni hagas `supabase db push --remote` contra el proyecto ya configurado.** La base original se creó manualmente en SQL Editor. Estas copias no están inscritas necesariamente en la tabla de historial `supabase_migrations`.
- Los archivos `01` y `02` se **reconstruyeron** a partir de las consultas del proyecto; los archivos `03`–`07` son copias de los scripts SQL originales que se usaron durante el desarrollo, renombrados para establecer un orden. **Aún no se ha probado una instalación desde cero.**
- Para obtener una *línea base exacta* del proyecto existente, se recomienda usar **Supabase CLI** y `supabase db pull --remote` en un checkout de prueba, **comparar el resultado** con estos archivos y conciliar el historial de migraciones antes del primer despliegue. No combinar ambas estrategias sin revisar duplicados.
- Los scripts no crean usuarios, administradores, datos personales ni pedidos ficticios. Solo se incluyen categorías iniciales genéricas.
- No guardar contraseñas, URI de conexión a PostgreSQL, `service_role`, `sb_secret_`, tokens QR ni exportaciones de `auth.users`.

## Orden lógico de dependencias

| Orden | Archivo | Qué configura |
|---|---|---|
| 1 | `20261203000001_perfiles_roles.sql` | `profiles`, `user_roles`, RLS, índice de administrador único y triggers de registro |
| 2 | `20261203000002_admin_personal.sql` | RPC para listar usuarios y asignar/quitar permisos de personal |
| 3 | `20261203000003_admin_tipos_acceso.sql` | RPC de listado con tipo de acceso solo para administración |
| 4 | `20261203000004_catalogo_productos.sql` | `categorias`, `productos`, validaciones, stock y políticas RLS |
| 5 | `20261203000005_pedidos_base.sql` | `pedidos`, `pedido_detalles`, RLS y creación transaccional de pedidos |
| 6 | `20261203000006_operacion_pedidos.sql` | Marcar pedidos listos y cancelarlos con motivo, devolviendo stock |
| 7 | `20261203000007_qr_entregas.sql` | Token QR separado, consulta exclusiva del cliente, confirmación e invalidación |

## Cómo probar una instalación nueva (después de revisar el esquema)

1. Crear un proyecto **de pruebas independiente** en Supabase. Nunca usar el de los pedidos reales para pruebas destructivas.
2. Instalar Supabase CLI y Docker según las instrucciones oficiales y crear/usar un entorno local.
3. Comparar el esquema generado por `supabase db pull --remote` del proyecto existente con las migraciones documentadas aquí.
4. Comprobar el orden, la creación de triggers en `auth.users`, los permisos RLS y las funciones RPC en una base vacía.
5. Probar inicio de sesión, administrador, cuenta de trabajador, catálogo, pedido, cancelación y entrega QR.
6. Solo cuando el equipo apruebe y las pruebas pasen, definir cómo se aplicarán nuevas migraciones con `db push` al entorno correspondiente.

Documentación oficial de Supabase:
- https://supabase.com/docs/guides/local-development/database-migrations
- https://supabase.com/docs/guides/deployment/database-migrations

## Cuenta administradora (configuración manual, no una migración)

La aplicación admite **como máximo una** fila con `rol = 'administrador'`, protegida por el índice único parcial. Debe crearse primero una cuenta controlada por el equipo, con credenciales seguras; posteriormente, un propietario autorizado del proyecto puede asignar el permiso desde SQL Editor. **Nunca incorporar un correo concreto ni la contraseña en una migración pública.**

## Límites de este respaldo

- Migraciones versionadas **no equivalen** a un backup de datos. No contienen usuarios, pedidos, imágenes, claves, plantillas de correo ni configuración de Google OAuth.
- El SQL de pedidos mantiene el campo heredado `pedidos.codigo_entrega`, pero la verificación de entrega real usa exclusivamente `pedido_entrega_codigos.codigo`. Documentamos la estructura histórica; cualquier eliminación del campo heredado debe hacerse en una migración futura revisada por el equipo.
- PostgreSQL y Supabase Auth deben estar disponibles; el SQL no se aplica a una base SQLite.
- Si ya existe un esquema diferente, `CREATE TABLE IF NOT EXISTS` no garantiza compatibilidad: compara columnas, políticas, índices y permisos antes de usar estos scripts.

# Origen y alcance de los SQL

Los SQL con números **03–07** son copias textuales recuperadas de los paquetes entregados durante el desarrollo de CafeterIA ESCOM v1.1 (únicamente se cambió el nombre del archivo para ordenar la secuencia). Los **01–02** se reconstruyeron desde las consultas SQL que se ejecutaron en el proyecto y las definiciones de perfiles/roles.

| Archivo migración | Procedencia |
|---|---|
| 01 | Definiciones de `profiles`, `user_roles`, triggers, grants y RLS reconstruidas |
| 02 | RPC `admin_listar_usuarios` (versión corregida para tipos `text`) y `admin_configurar_personal`, reconstruidas |
| 03 | ZIP `cafeteria_escom_admin_etiquetas_acceso_v11.zip` |
| 04 | ZIP `cafeteria_escom_productos_crud_v11.zip` |
| 05 | ZIP `cafeteria_escom_pedidos_base_v11.zip` |
| 06 | ZIP `cafeteria_escom_operacion_pedidos_v11.zip` |
| 07 | ZIP `cafeteria_escom_qr_entregas_v11.zip` |

**Validación efectuada al preparar el paquete:** todos los archivos están presentes y ordenados; no se ejecutó una base PostgreSQL/Supabase nueva. El repositorio original no almacena el historial de ejecuciones manuales de Supabase.

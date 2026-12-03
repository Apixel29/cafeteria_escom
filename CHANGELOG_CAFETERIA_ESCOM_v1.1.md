# CafeterIA ESCOM — Cambios de la versión 1.1

**Proyecto:** CafeterIA ESCOM — aplicación de pedidos para la cafetería de la ESCOM, IPN  
**Documento:** Resumen de modificaciones respecto al repositorio original  
**Fecha de corte:** 3 de diciembre de 2026  
**Repositorio original:** [Apixel29/cafeteria_escom](https://github.com/Apixel29/cafeteria_escom)  
**Fork de desarrollo:** [paulinarm12/cafeteria_escom](https://github.com/paulinarm12/cafeteria_escom)  
**Rama de trabajo:** `develop/v1.1`

> **Alcance:** Este documento integra los cambios revisados en el fork y las funciones implementadas y comprobadas durante el desarrollo local. **La versión remota todavía debe actualizarse con los últimos cambios de productos, pedidos y QR.** No significa que todas las funciones mencionadas estén ya fusionadas en la rama `main` del repositorio original.

## 1. Resumen ejecutivo

Partimos de una aplicación Flutter basada en **Clean Architecture**, Riverpod, GoRouter, Firebase/Firestore y SQLite, con varias pantallas y registros de demostración. En la versión 1.1 se avanzó hacia una aplicación funcional, conectada a **Supabase**, con autenticación de usuarios, permisos diferenciados, gestión de catálogo e inventario, pedidos reales y confirmación de entrega mediante código QR.

**Flujo de punta a punta comprobado:** el cliente registra un pedido de un café americano para entrega al salón; Supabase lo guarda y descuenta una existencia; administración/personal lo marca como listo; se genera el QR del cliente y, al escanearlo en otro dispositivo, el pedido aparece como **completado** tanto en la pantalla operativa como en *Mis pedidos*.

## 2. Comparación con el proyecto original

| Área | Repositorio original / estado inicial | Avance en v1.1 |
|---|---|---|
| Autenticación | Integración orientada a Firebase y comportamiento demostrativo cuando Firebase no estaba inicializado | Registro e inicio de sesión reales mediante Supabase Auth |
| Registro | Datos de usuario insuficientes para el perfil solicitado | Campos separados de nombre(s), apellidos, correo y contraseña; validaciones y confirmación de correo |
| Perfil | Podía mostrar datos ficticios, UID y rol | Nombre y correo reales; perfil personal sin UID ni rol visible |
| Identidad visual | Paleta guinda y diseño previo | Paleta azul inspirada en ESCOM, centralizada en `AppColors` |
| Permisos | Separación administrativa incompleta | Tres permisos internos: `cliente`, `trabajador` y `administrador`; cuenta administradora única en base de datos |
| Administración de cuentas | Pantalla sin gestión real | Listado real y habilitación/retiro del acceso de personal |
| Productos | Catálogo demostrativo y persistencia SQLite/Firebase | Catálogo central en Supabase; alta, consulta, edición, control de existencias y ocultar/reactivar productos |
| Menú del cliente | Productos de muestra locales | Consulta de productos reales disponibles; los ocultos dejan de mostrarse |
| Carrito | Pantalla vacía o pendiente | Selección de productos y cantidades; confirmación de pedidos reales |
| Entregas | Sin ciclo real completo | Pickup o entrega al salón; estados y confirmación de entrega con QR |
| Inventario | Datos de muestra | Descuento de existencias al realizar un pedido |
| Personal | Pantalla preliminar | Vista de pedidos, seguimiento de estados y acciones operativas |

## 3. Funcionalidad implementada

### 3.1 Autenticación y usuarios

- Inicialización de `supabase_flutter` en Flutter.
- Registro con al menos un nombre y un apellido, correo electrónico y contraseña.
- Correo de confirmación de Supabase y comprobación de que la cuenta queda confirmada.
- Inicio de sesión con cuentas reales, sin utilizar el usuario ficticio de demostración.
- Vista de perfil con nombre, apellidos y correo de la sesión real.
- **No se muestra el UID ni el rol en los perfiles personales.** En la **vista exclusiva de administración** sí se distingue visualmente entre *Cliente*, *Personal* y *Cuenta protegida*, porque es necesario para gestionar accesos; los UID siguen ocultos en la interfaz.
- Redirección personalizada de confirmación mediante deep link Android y pantalla de éxito preparada.

### 3.2 Accesos y seguridad

- Tabla `public.user_roles`, con los valores internos `cliente`, `trabajador` y `administrador`.
- Asignación automática del permiso de cliente a cuentas nuevas mediante trigger.
- Índice único parcial para impedir más de una cuenta con rol de administrador.
- Cuenta administrativa creada por separado, con permiso asignado desde Supabase (no desde el registro público).
- Panel inicial separado para cliente, personal y administración.
- Funciones SQL y políticas RLS para limitar las operaciones según la cuenta autenticada.
- Gestión de personal: consulta de cuentas y cambio entre acceso de cliente y trabajador desde el panel administrativo.

### 3.3 Administración de catálogo e inventario

- Tablas de categorías y productos en Supabase.
- Formulario de alta de productos con nombre, categoría, descripción, precio, existencias, URL opcional de imagen y disponibilidad.
- Consulta y edición de productos y stock.
- Opción de **ocultar/reactivar** productos en lugar de borrarlos físicamente.
- Menú del cliente conectado al catálogo real de Supabase; no presenta productos ocultos.
- Productos de prueba cargados durante las validaciones: café americano, chilaquiles verdes con pollo, torta de milanesa y molletes con jamón. **Sus precios y existencias son datos de desarrollo**, no precios oficiales de la cafetería.

### 3.4 Carrito, pedidos y operación

- Carrito con productos y cantidades.
- Dos modalidades de entrega: **pickup** (recoger en cafetería) y **entrega al salón** (con salón requerido).
- Tablas `pedidos` y `pedido_detalles`.
- Registro de pedidos desde Flutter mediante una función RPC de Supabase que calcula el total con los precios guardados en la base y valida el stock.
- Estados previstos: `pendiente`, `listo`, `completado` y `cancelado`.
- Pantalla *Mis pedidos* con artículos, total y estado.
- Pantalla operativa de pedidos para personal y administración, con identificación de la modalidad de entrega y el salón.
- Cambio de pedido a `listo` comprobado en pantalla.
- Flujo de cancelación con motivo obligatorio preparado; **falta validar de extremo a extremo** la cancelación y la restitución de inventario.

### 3.5 Confirmación de entrega por QR

- Generación de un código de entrega independiente del UID y del identificador visible del pedido.
- Pantalla **Mostrar QR de entrega** para pedidos listos.
- Escaneo con cámara desde el panel operativo.
- Validación del código por Supabase y cambio a `completado`.
- **Prueba exitosa en dos dispositivos**: el personal confirmó una entrega y cliente/operación mostraron el pedido completado.
- El código real de entrega debe manejarse como comprobante sensible; no compartir capturas legibles.

## 4. Evidencia de pruebas realizadas

| Prueba | Resultado observado |
|---|---|
| `flutter analyze` después de instalar el QR | `No issues found!` |
| Pruebas unitarias de autenticación | **13/13** aprobadas en la última ejecución reportada |
| Registro con Supabase | Cuenta creada, correo de confirmación recibido y cuenta confirmada |
| Inicio de sesión y perfil | Cuenta real, nombre y correo correctos |
| Administrador y cliente | Diferenciación de pantallas por permisos internos |
| Gestión de personal | Acceso de trabajador habilitado y retirado; estado reflejado en el panel |
| CRUD de productos | Alta y edición de existencias comprobadas; ocultar/reactivar comprobado visualmente |
| Menú del cliente | Productos de Supabase visibles; producto oculto ausente |
| Creación de pedido | Entrega al salón 3002: 1 café americano, total $25 MXN |
| Inventario | Café americano: **40 → 39** después del pedido |
| Preparación | Pedido marcado como **Listo** |
| Confirmación con QR | Pedido marcado como **Completado**, visible desde ambos dispositivos |

> Las pruebas unitarias indicadas cubren autenticación; todavía deben añadirse pruebas automáticas específicas para pedidos, inventario, RLS y QR.

## 5. Tecnologías y dependencias incorporadas

- **Flutter / Dart**: aplicación móvil Android.
- **Supabase**: autenticación, PostgreSQL, políticas RLS y llamadas RPC.
- **Riverpod**: gestión del estado.
- **GoRouter**: navegación.
- **`app_links`**: recepción de enlaces personalizados en Android.
- **`qr_flutter`**: representación del QR de entrega.
- **`mobile_scanner`**: lectura de QR con la cámara.
- **SQLite**: permanece en el proyecto por compatibilidad; el menú conectado a Supabase ya no depende del catálogo inicial de demostración.

**Migración pendiente:** la dependencia y algunos archivos antiguos de Firebase/Firestore todavía existen en el proyecto; no se consideran eliminados hasta revisar referencias, pruebas y dependencias.

## 6. Datos y configuración fuera de GitHub

GitHub **no guarda automáticamente** los cambios realizados directamente en el panel de Supabase. Es indispensable versionar posteriormente las migraciones SQL, en este orden lógico:

1. `profiles`, `user_roles`, sus triggers, índices y políticas.
2. Funciones administrativas de listado y asignación de personal.
3. Categorías, productos, índices y RLS.
4. Pedidos, detalles y función de creación segura que controla existencias.
5. Operación de pedidos: estados, cancelaciones y permisos.
6. Códigos y funciones de confirmación de entrega por QR.

Las migraciones utilizadas durante el desarrollo están en los paquetes de cada etapa; verificar y reunir esos scripts en `supabase/migrations/` **antes de afirmar que una instalación desde cero está automatizada**.

**Nunca subir:** contraseñas, claves secretas, tokens de entrega, respaldos con datos personales ni `.env` privados. La clave *publishable* de Supabase está diseñada para usarse desde el cliente, pero **no sustituye las políticas RLS**. No colocar la clave `service_role` ni claves `sb_secret_` en Flutter.

## 7. Pendientes priorizados

1. **Pruebas funcionales:** crear y completar un pedido pickup; cancelar otro pedido con motivo y comprobar la devolución de stock.
2. **Google OAuth real:** completar proveedor, credenciales y retorno a la aplicación. No utilizar inicio de sesión simulado.
3. **Correo:** configurar SMTP propio y plantilla de confirmación en español; por ahora el servicio predeterminado tiene límites de envío.
4. **Administración:** terminar la gestión segura de cuentas y mejorar formularios, estados, validaciones y experiencia de usuario.
5. **Personal:** validar una cuenta de trabajador independiente y permisos de lectura/operación desde ella.
6. **UI/UX:** pulir carrito, pedidos, listas, estados, imágenes y mensajes; mejorar el diseño responsivo.
7. **Seguridad y calidad:** incorporar pruebas de RLS/RPC, cancelar y QR, manejo de errores, actualización de sesión y documentación de instalación.
8. **Migración Firebase:** retirar dependencias y código obsoletos solo cuando se demuestre que ninguna función activa los utiliza.
9. **Documentación del despliegue:** incluir migraciones SQL y configuración de variables públicas y deep links, sin secretos.

## 8. Cómo ejecutar y comprobar el proyecto

```powershell
flutter pub get
flutter analyze
flutter test test/unit/usecases/auth_usecases_test.dart test/unit/viewmodels/auth_viewmodel_test.dart
flutter run -d emulator-5554
```

Para generar una APK de pruebas:

```powershell
flutter build apk --release
```

El archivo generado normalmente queda en `build/app/outputs/flutter-apk/app-release.apk`. La APK debe utilizarse solo con dispositivos de prueba autorizados y una configuración de Supabase adecuada.

## 9. Control de versiones y colaboración

- Desarrollo: `develop/v1.1` del fork de trabajo.
- **No se modificó la rama `main` del repositorio original.**
- Una vez comprobados los cambios, registrar este archivo como `CHANGELOG_CAFETERIA_ESCOM_v1.1.md` en la raíz del proyecto y crear un commit con el código actualizado.
- Se recomienda presentar los cambios mediante **Pull Request** hacia el repositorio original cuando el equipo los revise.
- El README original todavía describe Firebase como backend principal; deberá actualizarse después de cerrar la migración y respaldar las políticas SQL.

---

**Estado general:** versión 1.1 en desarrollo, con autenticación, perfiles, administración básica, catálogo real, carrito, pedidos y QR operativos en pruebas. El proyecto aún requiere pruebas de escenarios alternos, endurecimiento de seguridad, limpieza de Firebase y documentación de despliegue antes de considerarse una versión de producción.

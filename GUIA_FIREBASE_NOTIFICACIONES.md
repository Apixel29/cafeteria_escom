# Guía paso a paso: Firebase Cloud Messaging (FCM) + Supabase para CafeterIA ESCOM

Esta guía completa la activación de las **notificaciones push con la app cerrada o en segundo plano** (cambios de estado de pedido, producto agotado, nuevos pedidos al personal y aviso *"Ya estoy afuera del salón"*).

> Nota: Las **notificaciones locales del sistema** (con la app abierta) y las **sugerencias aleatorias estilo Rappi** (incluso con la app cerrada) ya funcionan sin necesitar Firebase. Firebase se utiliza para entregar avisos instantáneos desde el servidor cuando la app está cerrada.

---

## Paso 1. Ejecutar la migración SQL en Supabase

1. Abre tu proyecto en [Supabase Dashboard](https://supabase.com/dashboard) → **SQL Editor**.
2. Copia y ejecuta el contenido completo de:
   `supabase/migrations/20261207000022_push_y_aviso_salon.sql`
3. Verifica que se hayan creado:
   - La tabla `public.dispositivos_push`
   - La columna `aviso_salon_at` en `public.pedidos`
   - Las funciones RPC `registrar_dispositivo_push`, `eliminar_dispositivo_push` y `personal_avisar_llegada_salon`

---

## Paso 2. Crear el proyecto en Firebase y registrar la app Android

1. Entra a [Firebase Console](https://console.firebase.google.com/) e inicia sesión con tu cuenta de Google.
2. Haz clic en **Agregar proyecto** (por ejemplo, `cafeteria-escom`). Puedes desactivar Google Analytics si no lo necesitas.
3. En la vista general del proyecto, haz clic en el ícono de **Android** para registrar la app:
   - **Nombre del paquete de Android**: `com.escom.cafeteria_escom` *(debe coincidir exactamente con `applicationId` en `android/app/build.gradle.kts`)*.
   - **Apodo de la app** (opcional): `CafeterIA ESCOM`.
4. Haz clic en **Registrar app** y descarga el archivo **`google-services.json`**.
5. Coloca ese archivo exactamente en esta ruta de tu proyecto:
   ```text
   android/app/google-services.json
   ```
   *(El archivo `android/app/build.gradle.kts` ya detecta automáticamente `google-services.json` y activa el plugin de Google Services al compilar).*

---

## Paso 3. Generar la llave de cuenta de servicio (para enviar push desde Supabase)

1. En Firebase Console, abre el ícono de engrane ⚙️ → **Configuración del proyecto** → pestaña **Cuentas de servicio** (*Service accounts*).
2. En **Firebase Admin SDK**, haz clic en **Generar nueva clave privada** y confirma.
3. Se descargará un archivo `.json` (guárdalo en un lugar seguro; **nunca lo subas a GitHub**).

---

## Paso 4. Configurar secretos y desplegar la Edge Function en Supabase

1. Abre tu proyecto en Supabase Dashboard → **Edge Functions** → **Secrets** (o usa Supabase CLI):
   - Agrega el secreto **`FIREBASE_SERVICE_ACCOUNT_JSON`** pegando el contenido completo del archivo `.json` del Paso 3 (en una sola línea o JSON válido).
   - *(Recomendado)* Agrega el secreto **`PUSH_WEBHOOK_SECRET`** con una clave aleatoria larga (por ejemplo, generada por ti) para proteger el webhook.
2. Despliega la Edge Function `enviar-notificacion-push`:
   ```powershell
   supabase functions deploy enviar-notificacion-push --no-verify-jwt
   ```
   *(También puedes crear/pegar el código de `supabase/functions/enviar-notificacion-push/index.ts` directamente desde Supabase Dashboard → Edge Functions).*

---

## Paso 5. Conectar el Database Webhook en Supabase

1. En Supabase Dashboard ve a **Database** → **Webhooks** → **Create a new hook**.
2. Configúralo así:
   - **Name**: `enviar_push_notificaciones`
   - **Table**: `public.notificaciones`
   - **Events**: marca únicamente **`INSERT`**
   - **Type**: `Supabase Edge Functions` (o `HTTP Request` apuntando a `https://gzwwnsxhsroiyuhhfigf.supabase.co/functions/v1/enviar-notificacion-push`)
   - **Method**: `POST`
   - **HTTP Headers**:
     - `Content-Type`: `application/json`
     - Si configuraste `PUSH_WEBHOOK_SECRET`, agrega también:
       `x-webhook-secret`: `<el mismo valor que pusiste en PUSH_WEBHOOK_SECRET>`
3. Guarda el webhook.

---

## Paso 6. Compilar y probar en tu celular Android

1. Limpia y compila la app después de colocar `android/app/google-services.json`:
   ```powershell
   flutter clean
   flutter pub get
   flutter run
   ```
2. Inicia sesión en la app y acepta el permiso de notificaciones cuando Android lo solicite.
3. Verifica en Supabase → **Table Editor** → `dispositivos_push` que aparezca el token de tu dispositivo.
4. Cierra la app por completo (deslízala desde recientes).
5. Desde otra cuenta (empleado o administrador), cambia el estado de un pedido o presiona **"Avisar: ya estoy afuera del salón"** en un pedido de salón en estado `listo`.
6. La notificación nativa deberá llegar al instante a la barra de notificaciones del sistema con sonido y vibración.

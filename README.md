# CafeterIA ESCOM ☕📱

> **Aplicación de pedidos en línea y gestión para la cafetería de la ESCOM - IPN.**  
> Proyecto desarrollado para la asignatura **Desarrollo de Aplicaciones Móviles Nativas (DAMN - 20271)**.

---

## 📌 Documentación Completa

Para revisar la especificación completa, arquitectura limpia, alineación con la rúbrica y reporte de inicialización, consulta:
👉 **[PROYECTO_CAFETERIA_ESCOM.md](./PROYECTO_CAFETERIA_ESCOM.md)**

---

## 🚀 Arquitectura y Tecnologías Principales

- **Framework:** Flutter 3.44+ / Dart 3.12+
- **Arquitectura:** Clean Architecture en 3 capas (Presentation, Domain, Data)
- **Gestor de Estado:** Flutter Riverpod
- **Enrutamiento:** GoRouter
- **Backend & Nube:** Supabase (Auth, PostgreSQL con RLS y Realtime)
- **Base de Datos Local (Offline):** SQLite (`sqflite`)
- **Diseño Visual:** Material Design 3 con colores institucionales IPN/ESCOM

---

## 🛠️ Comandos de Inicio

```bash
# Instalar dependencias
flutter pub get

# Ejecutar análisis estático (0 issues)
flutter analyze

# Ejecutar pruebas automatizadas
flutter test

# Correr la app en emulador o dispositivo
flutter run
```

---

## ✨ Cambios realizados en la rama `cambios_hector`

Resumen de optimizaciones y nuevas funcionalidades integradas:

- **Limpieza de Firebase:** Eliminación de dependencias y código residual de Firebase y `google_sign_in` (manteniendo Google OAuth mediante `supabase_flutter`).
- **Productos por días específicos (`dias_disponibles`):** Nueva columna en `public.productos` para definir venta de lunes a viernes o días específicos, filtrado automático en el menú del cliente, alerta informativa de fines de semana, selector de días en el panel de administrador y desactivación automática de *"Mostrar en el menú"* cuando el stock llega a `0`.
- **Botón flotante circular de QR:** Acceso rápido al escáner QR en la esquina inferior derecha en los dashboards de administrador y empleado.
- **Escáner QR con recuadro enfocado:** Ventana central de escaneo (`scanWindow`) con esquinas remarcadas y área exterior al 50% de opacidad.
- **Modo oscuro Material 3:** Rediseño con escala de grises de elevación tonal, textos claros de alto contraste y eliminación de colores fijos de modo claro en todas las pantallas (manteniendo fondo blanco exclusivo para lectura de códigos QR).
- **Rediseño del menú del cliente (estilo Rappi):** Buscador estilo píldora, sección **Menú del Día** (especiales del día o sugerencias destacadas), carrusel horizontal de **Categorías** con desplazamiento automático a la lista filtrada y tarjetas de **Productos**.
- **Validación estricta de salones ESCOM:** Validación de 4 dígitos en carrito y en Supabase (`public.crear_pedido`) para edificios `1000`–`4000`, pisos `000`–`200` y salones `01`–`13`.
- **Método de pago y cambio en salón:** Selección de **efectivo**, **tarjeta** o **transferencia** guardada en BD; recuadro con datos bancarios y aviso de comprobante para transferencia, aviso de terminal portátil para tarjeta en salón, y campo de monto con ícono `$`, separador de miles (`,`) y cálculo automático de cambio para efectivo en salón.
- **Estados de pedido y cancelación por cliente:** Flujo `pendiente` → `preparando` → `listo` → `entregado` (más `cancelado`), barra de progreso en *Mis Pedidos* y botón **Cancelar pedido** habilitado únicamente mientras el pedido sigue en `pendiente`.
- **Actualización en tiempo real (Supabase Realtime):** Sincronización automática en vivo para las vistas de cliente, empleado y administrador, con cierre automático del diálogo QR del cliente al confirmarse la entrega.
- **Rediseño del Dashboard del empleado:** Resumen compacto en una sola línea (íconos + conteos), cola **FIFO** con los 3 pedidos pendientes más antiguos, tarjetas resumidas y modal completo al tocar un pedido con cambio de estado, cancelación y opción **Marcar agotado / Deshacer** por producto (respaldando el stock previo, recalculando total/cambio en vivo, bloqueando la salida si no quedan productos activos y mostrando precios y tachado de agotados al cliente).

### Migraciones SQL agregadas (`supabase/migrations/`)
1. `20261206000009_productos_dias_venta.sql`
2. `20261206000010_validar_salones_escom.sql`
3. `20261206000011_metodo_pago_pedidos.sql`
4. `20261206000012_estados_y_cancelacion_cliente.sql`
5. `20261206000013_realtime_pedidos.sql`
6. `20261206000014_personal_marcar_agotado.sql`

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Manejador de mensajes FCM en segundo plano o cuando la app esta cerrada.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('FCM background init omitido: $e');
  }

  // Si el mensaje incluye bloque `notification`, Android/iOS ya muestra la
  // notificacion nativa automaticamente. Si viene solo con `data`, la creamos.
  if (message.notification == null && message.data.isNotEmpty) {
    final titulo = (message.data['titulo'] ?? 'CafeterIA ESCOM').toString();
    final cuerpo = (message.data['mensaje'] ??
            'Tienes una actualización de tu pedido.')
        .toString();
    final tipo = (message.data['tipo'] ?? 'general').toString();
    final notificacionId = message.data['notificacion_id']?.toString();

    await NotificationService.instance.ensureLocalInitialized();
    await NotificationService.instance.mostrarNotificacionPedido(
      titulo: titulo,
      cuerpo: cuerpo,
      notificacionId: notificacionId,
      tipo: tipo,
    );
  }
}

/// Servicio centralizado de notificaciones nativas (locales + FCM) y
/// sugerencias aleatorias estilo Rappi para clientes.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String channelPedidosId = 'cafeteria_pedidos_v1';
  static const String channelSugerenciasId = 'cafeteria_sugerencias_v1';
  static const String _prefSugerenciasKey = 'cafeteria_promos_activas';
  static const int _promoIdBase = 7000;
  static const int _promoMaxCount = 15;

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Set<String> _shownIds = <String>{};

  bool _localInitialized = false;
  bool _firebaseDisponible = false;
  String? _ultimoTokenFcm;
  StreamSubscription<RemoteMessage>? _subOnMessage;
  StreamSubscription<String>? _subTokenRefresh;

  bool get firebaseDisponible => _firebaseDisponible;

  /// Inicializa notificaciones locales, canales de Android, zona horaria CDMX
  /// y Firebase Cloud Messaging (si google-services.json esta configurado).
  Future<void> initialize() async {
    await ensureLocalInitialized();
    await _inicializarFirebaseSiDisponible();
  }

  Future<void> ensureLocalInitialized() async {
    if (_localInitialized) return;

    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('America/Mexico_City'));
    } catch (_) {
      // Si falla por alguna plataforma atipica, se conserva tz.local.
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    try {
      await _local.initialize(settings);

      final androidPlugin = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelPedidosId,
            'Pedidos y entregas',
            description:
                'Avisos importantes sobre el estado de tus pedidos y entregas al salón.',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelSugerenciasId,
            'Sugerencias y antojos',
            description:
                'Sugerencias aleatorias para pedir comida en CafeterIA ESCOM.',
            importance: Importance.defaultImportance,
            playSound: true,
          ),
        );
      }

      _localInitialized = true;
    } catch (e) {
      debugPrint('Notificaciones locales no disponibles en esta plataforma: $e');
    }
  }

  Future<void> _inicializarFirebaseSiDisponible() async {
    if (_firebaseDisponible || kIsWeb) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _firebaseDisponible = true;

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _subOnMessage?.cancel();
      _subOnMessage = FirebaseMessaging.onMessage.listen((message) {
        final titulo = message.notification?.title ??
            message.data['titulo']?.toString() ??
            'CafeterIA ESCOM';
        final cuerpo = message.notification?.body ??
            message.data['mensaje']?.toString() ??
            'Tienes una actualización de tu pedido.';
        final notificacionId = message.data['notificacion_id']?.toString();
        final tipo = message.data['tipo']?.toString() ?? 'general';

        unawaited(
          mostrarNotificacionPedido(
            titulo: titulo,
            cuerpo: cuerpo,
            notificacionId: notificacionId,
            tipo: tipo,
          ),
        );
      });

      _subTokenRefresh?.cancel();
      _subTokenRefresh =
          FirebaseMessaging.instance.onTokenRefresh.listen((nuevoToken) {
        _ultimoTokenFcm = nuevoToken;
        unawaited(_registrarTokenEnSupabase(nuevoToken));
      });
    } catch (e) {
      _firebaseDisponible = false;
      debugPrint(
        'Firebase aún no configurado en este dispositivo (falta google-services.json): $e',
      );
    }
  }

  /// Solicita permiso nativo de notificaciones al sistema (Android 13+ / iOS).
  Future<bool> solicitarPermisos() async {
    await ensureLocalInitialized();
    bool permitido = true;

    try {
      if (!kIsWeb && Platform.isAndroid) {
        final status = await Permission.notification.status;
        if (!status.isGranted) {
          final nuevo = await Permission.notification.request();
          permitido = nuevo.isGranted;
        }
        final androidPlugin = _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      } else if (!kIsWeb && Platform.isIOS) {
        final iosPlugin = _local.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final ok = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        permitido = ok ?? true;
      }

      if (_firebaseDisponible) {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        permitido = settings.authorizationStatus ==
                AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
      }
    } catch (e) {
      debugPrint('Error solicitando permisos de notificación: $e');
    }

    return permitido;
  }

  /// Debe llamarse una vez confirmada la sesion y el rol del usuario.
  Future<void> onUserAuthenticated({required String rol}) async {
    await ensureLocalInitialized();
    await solicitarPermisos();

    if (_firebaseDisponible) {
      await _sincronizarTokenFcm();
    }

    if (rol == 'cliente') {
      final activas = await estanSugerenciasActivas();
      if (activas) {
        await programarSugerenciasAleatorias();
      } else {
        await cancelarSugerenciasProgramadas();
      }
    } else {
      await cancelarSugerenciasProgramadas();
    }
  }

  /// Limpia token FCM del servidor y cancela sugerencias locales antes de cerrar sesion.
  Future<void> onUserSignedOut() async {
    try {
      final token = _ultimoTokenFcm ??
          (_firebaseDisponible
              ? await FirebaseMessaging.instance.getToken()
              : null);
      if (token != null &&
          token.isNotEmpty &&
          Supabase.instance.client.auth.currentSession != null) {
        await Supabase.instance.client.rpc(
          'eliminar_dispositivo_push',
          params: <String, dynamic>{'p_token': token},
        );
      }
    } catch (e) {
      debugPrint('No se pudo eliminar token FCM al cerrar sesión: $e');
    }

    _shownIds.clear();
    await cancelarSugerenciasProgramadas();
  }

  Future<void> _sincronizarTokenFcm() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return;
      _ultimoTokenFcm = token.trim();
      await _registrarTokenEnSupabase(_ultimoTokenFcm!);
    } catch (e) {
      debugPrint('No se pudo obtener token FCM: $e');
    }
  }

  Future<void> _registrarTokenEnSupabase(String token) async {
    if (Supabase.instance.client.auth.currentSession == null) return;
    final plataforma = kIsWeb
        ? 'web'
        : Platform.isIOS
            ? 'ios'
            : 'android';
    try {
      await Supabase.instance.client.rpc(
        'registrar_dispositivo_push',
        params: <String, dynamic>{
          'p_token': token,
          'p_plataforma': plataforma,
        },
      );
    } catch (e) {
      debugPrint('No se pudo registrar token push en Supabase: $e');
    }
  }

  /// Muestra una notificacion nativa del sistema para eventos de pedidos.
  /// Evita duplicados cuando coinciden Realtime y FCM en primer plano.
  Future<void> mostrarNotificacionPedido({
    required String titulo,
    required String cuerpo,
    String? notificacionId,
    String tipo = 'general',
  }) async {
    await ensureLocalInitialized();
    if (!_localInitialized) return;

    final key = notificacionId?.trim();
    if (key != null && key.isNotEmpty) {
      if (_shownIds.contains(key)) return;
      if (_shownIds.length >= 200) {
        _shownIds.remove(_shownIds.first);
      }
      _shownIds.add(key);
    }

    final esUrgente = tipo == 'llegada_salon' || tipo == 'listo';
    final int id = key != null && key.isNotEmpty
        ? (key.hashCode & 0x7fffffff) % 500000 + 10000
        : DateTime.now().millisecondsSinceEpoch.remainder(500000) + 10000;

    final androidDetails = AndroidNotificationDetails(
      channelPedidosId,
      'Pedidos y entregas',
      channelDescription:
          'Avisos importantes sobre el estado de tus pedidos y entregas al salón.',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      ticker: titulo,
      styleInformation: BigTextStyleInformation(cuerpo),
      category: esUrgente
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.status,
    );

    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    try {
      await _local.show(
        id,
        titulo,
        cuerpo,
        NotificationDetails(android: androidDetails, iOS: darwinDetails),
        payload: tipo,
      );
    } catch (e) {
      debugPrint('Error mostrando notificación local: $e');
    }
  }

  /// Consulta si el cliente tiene activas las notificaciones aleatorias de antojos.
  Future<bool> estanSugerenciasActivas() async {
    try {
      final raw = await _storage.read(key: _prefSugerenciasKey);
      if (raw == null) return true;
      return raw == 'true';
    } catch (_) {
      return true;
    }
  }

  /// Activa o desactiva las notificaciones aleatorias estilo Rappi para el cliente.
  Future<void> setSugerenciasActivas(bool activas) async {
    try {
      await _storage.write(
        key: _prefSugerenciasKey,
        value: activas ? 'true' : 'false',
      );
    } catch (_) {}

    if (activas) {
      await solicitarPermisos();
      await programarSugerenciasAleatorias();
    } else {
      await cancelarSugerenciasProgramadas();
    }
  }

  Future<void> cancelarSugerenciasProgramadas() async {
    await ensureLocalInitialized();
    if (!_localInitialized) return;
    for (int i = 0; i < _promoMaxCount; i++) {
      try {
        await _local.cancel(_promoIdBase + i);
      } catch (_) {}
    }
  }

  /// Programa notificaciones locales aleatorias para los proximos dias habiles
  /// (lunes a viernes) en horarios de comida ESCOM, funcionando incluso con la app cerrada.
  Future<void> programarSugerenciasAleatorias() async {
    await ensureLocalInitialized();
    if (!_localInitialized) return;
    await cancelarSugerenciasProgramadas();

    final productos = await _obtenerProductosDestacados();
    final random = Random();
    final ahora = tz.TZDateTime.now(tz.local);

    // Ventanas: desayuno (08:30-10:30), comida (12:45-15:15), tarde (16:15-18:15)
    const ventanas = <(int, int, int, int)>[
      (8, 30, 10, 30),
      (12, 45, 15, 15),
      (16, 15, 18, 15),
    ];

    int programadas = 0;

    for (int offsetDia = 0;
        offsetDia < 8 && programadas < _promoMaxCount;
        offsetDia++) {
      final fechaBase = ahora.add(Duration(days: offsetDia));
      // Solo lunes (1) a viernes (5), horario escolar ESCOM.
      if (fechaBase.weekday == DateTime.saturday ||
          fechaBase.weekday == DateTime.sunday) {
        continue;
      }

      // Elegir aleatoriamente 2 de las 3 ventanas por dia para sentirse natural.
      final indices = <int>[0, 1, 2]..shuffle(random);
      final elegidas = indices.take(2).toList()..sort();

      for (final idx in elegidas) {
        if (programadas >= _promoMaxCount) break;
        final (hIni, mIni, hFin, mFin) = ventanas[idx];
        final minInicio = hIni * 60 + mIni;
        final minFin = hFin * 60 + mFin;
        final minElegido = minInicio + random.nextInt(minFin - minInicio + 1);

        final fechaNotif = tz.TZDateTime(
          tz.local,
          fechaBase.year,
          fechaBase.month,
          fechaBase.day,
          minElegido ~/ 60,
          minElegido % 60,
        );

        // Solo programar si falta al menos 15 minutos.
        if (!fechaNotif.isAfter(ahora.add(const Duration(minutes: 15)))) {
          continue;
        }

        final (titulo, cuerpo) = _generarMensajeSugerencia(
          random: random,
          ventanaIdx: idx,
          productos: productos,
        );

        final androidDetails = AndroidNotificationDetails(
          channelSugerenciasId,
          'Sugerencias y antojos',
          channelDescription:
              'Sugerencias aleatorias para pedir comida en CafeterIA ESCOM.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(cuerpo),
        );

        const darwinDetails = DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        );

        try {
          await _local.zonedSchedule(
            _promoIdBase + programadas,
            titulo,
            cuerpo,
            fechaNotif,
            NotificationDetails(android: androidDetails, iOS: darwinDetails),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: 'sugerencia',
          );
          programadas++;
        } catch (e) {
          debugPrint('Error programando sugerencia #$programadas: $e');
        }
      }
    }
  }

  Future<List<String>> _obtenerProductosDestacados() async {
    try {
      if (Supabase.instance.client.auth.currentSession == null) {
        return const [];
      }
      final rows = await Supabase.instance.client
          .from('productos')
          .select('nombre')
          .eq('disponible', true)
          .gt('stock', 0)
          .limit(25);
      return rows
          .map((r) => (r['nombre'] ?? '').toString().trim())
          .where((n) => n.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  (String, String) _generarMensajeSugerencia({
    required Random random,
    required int ventanaIdx,
    required List<String> productos,
  }) {
    final producto =
        productos.isNotEmpty ? productos[random.nextInt(productos.length)] : null;

    if (producto != null && random.nextBool()) {
      final opcionesProducto = <(String, String)>[
        (
          '¿Se te antoja $producto?',
          'Pídelo desde CafeterIA ESCOM y recógelo sin hacer fila o recíbelo en tu salón.',
        ),
        (
          'Hoy hay $producto disponible 😋',
          'Aparta el tuyo antes de que se agote entre clases.',
        ),
        (
          'Pausa entre clases con $producto',
          'Haz tu pedido en segundos desde tu celular en CafeterIA ESCOM.',
        ),
      ];
      return opcionesProducto[random.nextInt(opcionesProducto.length)];
    }

    final bancoPorVentana = switch (ventanaIdx) {
      0 => const <(String, String)>[
          (
            '¡Empieza tus clases con energía! ☕',
            'Pide tu desayuno en CafeterIA ESCOM sin esperar en la fila.',
          ),
          (
            '¿Hambre en la primera clase? 🥐',
            'Revisa el menú de hoy y recíbelo directo en tu salón.',
          ),
          (
            'Tu desayuno te está esperando',
            'Ordena desde la app y pasa solo por tu pedido listo.',
          ),
        ],
      1 => const <(String, String)>[
          (
            '¡Ya huele a hora de comida! 🍽️',
            'Checa lo que hay hoy en CafeterIA ESCOM y pide antes de la hora pico.',
          ),
          (
            '¿Sin tiempo entre clases? ⚡',
            'Pide ahora en CafeterIA ESCOM y nosotros te avisamos cuando esté listo.',
          ),
          (
            'Recarga pilas en ESCOM 🌮',
            'Haz tu pedido desde el salón y evita la fila de la cafetería.',
          ),
        ],
      _ => const <(String, String)>[
          (
            '¿Un antojo para la tarde? 🍪',
            'Entra a CafeterIA ESCOM y descubre qué sigue disponible hoy.',
          ),
          (
            '¡Aún alcanzas algo rico! ✨',
            'Pide un snack o bebida en CafeterIA ESCOM antes de tu última clase.',
          ),
          (
            'Consentirte entre prácticas se vale 😉',
            'Ordena en un toque y te lo llevamos hasta tu salón.',
          ),
        ],
    };

    return bancoPorVentana[random.nextInt(bancoPorVentana.length)];
  }
}

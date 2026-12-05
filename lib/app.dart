import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/app_theme.dart';
import 'core/constants/app_routes.dart';

/// Aplicacion principal. El enlace se detecta aqui, pero Supabase es quien
/// verifica la autenticacion: no confiamos en el enlace por si solo.
class CafeteriaApp extends ConsumerStatefulWidget {
  const CafeteriaApp({super.key});

  @override
  ConsumerState<CafeteriaApp> createState() => _CafeteriaAppState();
}

class _CafeteriaAppState extends ConsumerState<CafeteriaApp> {
  StreamSubscription<Uri>? _suscripcionEnlaces;
  StreamSubscription<AuthState>? _suscripcionAuth;
  bool _enlaceConfirmacionRecibido = false;
  bool _navegacionProgramada = false;

  @override
  void initState() {
    super.initState();

    final enlaces = AppLinks();

    // Detectar tanto el enlace que abrio la app como los posteriores.
    _suscripcionEnlaces = enlaces.uriLinkStream.listen(
      _procesarEnlace,
      onError: (Object error) {
        debugPrint('No se pudo leer el enlace: $error');
      },
    );

    // Supabase procesa el enlace y emite un cambio de autenticacion.
    _suscripcionAuth = Supabase.instance.client.auth.onAuthStateChange.listen(
      (data) {
        debugPrint('EVENTO SUPABASE: ${data.event}');

        if (data.event == AuthChangeEvent.passwordRecovery) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            ref.read(appRouterProvider).go(
                  AppRoutes.resetPassword,
                  extra: true,
                );
          });
          return;
        }

        _mostrarConfirmacionSiProcede();
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Error al verificar sesion de Supabase: $error');
      },
    );

    // Protege el caso en que Android abrio la app desde cero.
    _leerEnlaceInicial(enlaces);
  }

  Future<void> _leerEnlaceInicial(AppLinks enlaces) async {
    try {
      final enlace = await enlaces.getInitialLink();
      if (enlace != null && mounted) _procesarEnlace(enlace);
    } catch (error) {
      debugPrint('No se pudo obtener el enlace inicial: $error');
    }
  }

  void _procesarEnlace(Uri enlace) {
    if (enlace.scheme != 'com.escom.cafeteriaescom' ||
        enlace.host != 'login-callback') {
      return;
    }

    _enlaceConfirmacionRecibido = true;
    _mostrarConfirmacionSiProcede();
  }

  void _mostrarConfirmacionSiProcede() {
    if (!mounted || !_enlaceConfirmacionRecibido || _navegacionProgramada) {
      return;
    }

    // Solo navegar si Supabase ya tiene una sesion verificada.
    final usuario = Supabase.instance.client.auth.currentUser;
    if (usuario?.emailConfirmedAt == null ||
        Supabase.instance.client.auth.currentSession == null) {
      return;
    }

    _navegacionProgramada = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navegacionProgramada = false;
      if (!mounted || !_enlaceConfirmacionRecibido) return;
      _enlaceConfirmacionRecibido = false;
      ref.read(appRouterProvider).go(AppRoutes.emailConfirmed);
    });
  }

  @override
  void dispose() {
    _suscripcionEnlaces?.cancel();
    _suscripcionAuth?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'CafeterIA ESCOM',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}


import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/services/notification_service.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../admin/admin_dashboard_screen.dart';
import '../staff/staff_home_screen.dart';
import 'home_screen.dart';

class _AccesoUsuario {
  final String rol;
  final bool perfilCompleto;

  const _AccesoUsuario({
    required this.rol,
    required this.perfilCompleto,
  });
}

/// Verifica el acceso y solicita completar el perfil
/// cuando todavia no existe en Supabase.
class AccessHomeScreen extends ConsumerStatefulWidget {
  const AccessHomeScreen({super.key});

  @override
  ConsumerState<AccessHomeScreen> createState() =>
      _AccessHomeScreenState();
}

class _AccessHomeScreenState
    extends ConsumerState<AccessHomeScreen> {
  late Future<_AccesoUsuario?> _accessFuture;

  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _apellidosController = TextEditingController();

  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _accessFuture = _consultarAcceso();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _apellidosController.dispose();
    super.dispose();
  }

  Future<_AccesoUsuario?> _consultarAcceso() async {
    final client = Supabase.instance.client;
    final usuario = client.auth.currentUser;

    if (usuario == null ||
        client.auth.currentSession == null) {
      return null;
    }

    // El rol siempre se consulta en Supabase.
    final registroRol = await client
        .from('user_roles')
        .select('rol')
        .eq('user_id', usuario.id)
        .maybeSingle();

    final rol = registroRol?['rol'];

    if (rol is! String) {
      return null;
    }

    // Revisamos si el usuario ya tiene perfil.
    final perfil = await client
        .from('profiles')
        .select('nombre, apellidos')
        .eq('id', usuario.id)
        .maybeSingle();

    final nombre =
        (perfil?['nombre'] ?? '').toString().trim();

    final apellidos =
        (perfil?['apellidos'] ?? '').toString().trim();

    // Sincronizar permisos, token push FCM y sugerencias según el rol real.
    unawaited(NotificationService.instance.onUserAuthenticated(rol: rol));

    return _AccesoUsuario(
      rol: rol,
      perfilCompleto:
          nombre.length >= 2 && apellidos.length >= 2,
    );
  }

  Future<void> _guardarPerfil() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final client = Supabase.instance.client;
    final usuario = client.auth.currentUser;

    if (usuario == null ||
        client.auth.currentSession == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tu sesion ha expirado. Inicia sesion nuevamente.',
          ),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _guardando = true;
    });

    try {
      final metadata =
          usuario.userMetadata ?? <String, dynamic>{};

      final foto =
          (metadata['avatar_url'] ?? '').toString().trim();

      // Solo creamos el perfil del usuario autenticado.
      // El rol NO se modifica desde esta pantalla.
      await client.from('profiles').insert({
        'id': usuario.id,
        'nombre': _nombreController.text.trim(),
        'apellidos': _apellidosController.text.trim(),
        if (foto.startsWith('https://'))
          'avatar_url': foto,
      });

      // Actualizar el usuario guardado en Riverpod.
      await ref
          .read(authViewModelProvider.notifier)
          .checkStatus();

      if (!mounted) return;

      // Volver a consultar el perfil y los permisos.
      setState(() {
        _accessFuture = _consultarAcceso();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '¡Tu perfil se guardo correctamente!',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo guardar el perfil. '
            'Verifica tu conexion e intentalo nuevamente.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  Future<void> _cerrarSesion() async {
    try {
      await ref
          .read(authViewModelProvider.notifier)
          .logout();

      if (mounted) {
        context.go(AppRoutes.login);
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo cerrar sesion. Intenta nuevamente.',
          ),
        ),
      );
    }
  }

  Widget _pantallaCompletarPerfil() {
    final usuario =
        Supabase.instance.client.auth.currentUser;

    final metadata =
        usuario?.userMetadata ?? <String, dynamic>{};

    final nombreGoogle = (
      metadata['full_name'] ??
      metadata['name'] ??
      ''
    ).toString().trim();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Completar mi perfil'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),

                Icon(
                  Icons.account_circle_outlined,
                  size: 78,
                  color: AppColors.primaryOf(context),
                ),

                const SizedBox(height: 20),

                Text(
                  '¡Bienvenido a CafeterIA ESCOM!',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge,
                ),

                const SizedBox(height: 12),

                const Text(
                  'Antes de continuar, confirma tu '
                  'nombre y apellidos para tus pedidos.',
                  textAlign: TextAlign.center,
                ),

                if (nombreGoogle.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Google muestra: $nombreGoogle',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],

                const SizedBox(height: 30),

                TextFormField(
                  controller: _nombreController,
                  enabled: !_guardando,
                  textCapitalization:
                      TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre o nombres',
                    prefixIcon:
                        Icon(Icons.person_outline),
                  ),
                  validator: (valor) {
                    if (valor == null ||
                        valor.trim().length < 2) {
                      return 'Ingresa al menos un nombre';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                TextFormField(
                  controller: _apellidosController,
                  enabled: !_guardando,
                  textCapitalization:
                      TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Apellido o apellidos',
                    prefixIcon:
                        Icon(Icons.badge_outlined),
                  ),
                  validator: (valor) {
                    if (valor == null ||
                        valor.trim().length < 2) {
                      return 'Ingresa al menos un apellido';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 30),

                ElevatedButton(
                  onPressed:
                      _guardando ? null : _guardarPerfil,
                  child: _guardando
                      ? const CircularProgressIndicator()
                      : const Text(
                          'Guardar y continuar',
                        ),
                ),

                const SizedBox(height: 12),

                TextButton(
                  onPressed:
                      _guardando ? null : _cerrarSesion,
                  child: const Text('Cerrar sesion'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AccesoUsuario?>(
      future: _accessFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState !=
            ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError ||
            snapshot.data == null) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Acceso a CafeterIA'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline,
                      size: 54,
                      color: AppColors.primaryOf(context),
                    ),

                    const SizedBox(height: 18),

                    const Text(
                      'No pudimos verificar tu acceso.',
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 24),

                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _accessFuture =
                              _consultarAcceso();
                        });
                      },
                      child: const Text(
                        'Volver a intentar',
                      ),
                    ),

                    TextButton(
                      onPressed: _cerrarSesion,
                      child: const Text(
                        'Cerrar sesion',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final acceso = snapshot.data!;

        // No permite continuar sin perfil completo.
        if (!acceso.perfilCompleto) {
          return _pantallaCompletarPerfil();
        }

        // El rol viene de public.user_roles.
        switch (acceso.rol) {
          case 'administrador':
            return const AdminDashboardScreen();

          case 'trabajador':
            return const StaffHomeScreen();

          case 'cliente':
            return const HomeScreen();

          default:
            return Scaffold(
              appBar: AppBar(
                title: const Text(
                  'Acceso a CafeterIA',
                ),
              ),
              body: Center(
                child: TextButton(
                  onPressed: _cerrarSesion,
                  child: const Text(
                    'No se pudo habilitar tu acceso. '
                    'Cerrar sesion',
                  ),
                ),
              ),
            );
        }
      },
    );
  }
}

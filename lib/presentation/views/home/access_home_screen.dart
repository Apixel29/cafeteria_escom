import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../admin/admin_dashboard_screen.dart';
import '../staff/staff_home_screen.dart';
import 'home_screen.dart';

/// Decide la pantalla inicial usando la sesion y los permisos REALES.
/// No mostramos permisos ni identificadores en la interfaz.
class AccessHomeScreen extends ConsumerStatefulWidget {
  const AccessHomeScreen({super.key});

  @override
  ConsumerState<AccessHomeScreen> createState() => _AccessHomeScreenState();
}

class _AccessHomeScreenState extends ConsumerState<AccessHomeScreen> {
  late Future<String?> _accessFuture;

  @override
  void initState() {
    super.initState();
    _accessFuture = _consultarAcceso();
  }

  Future<String?> _consultarAcceso() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null || client.auth.currentSession == null) {
      return null;
    }

    // La politica RLS existente permite consultar el registro propio.
    final result = await client
        .from('user_roles')
        .select('rol')
        .eq('user_id', user.id)
        .maybeSingle();
    return result?['rol'] as String?;
  }

  Future<void> _cerrarSesion() async {
    try {
      await ref.read(authViewModelProvider.notifier).logout();
      if (mounted) context.go('/login');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cerrar sesión. Intenta de nuevo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _accessFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Acceso a CafeterIA')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline,
                        size: 54, color: AppColors.primary),
                    const SizedBox(height: 18),
                    const Text(
                      'No pudimos verificar tu acceso.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Comprueba tu conexión o vuelve a iniciar sesión.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () => setState(() {
                        _accessFuture = _consultarAcceso();
                      }),
                      child: const Text('Volver a intentar'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _cerrarSesion,
                      child: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        switch (snapshot.data!) {
          case 'administrador':
            return const AdminDashboardScreen();
          case 'trabajador':
            return const StaffHomeScreen();
          case 'cliente':
            return const HomeScreen();
          default:
            return Scaffold(
              appBar: AppBar(title: const Text('Acceso a CafeterIA')),
              body: Center(
                child: TextButton(
                  onPressed: _cerrarSesion,
                  child: const Text('No se pudo habilitar tu acceso. Cerrar sesión'),
                ),
              ),
            );
        }
      },
    );
  }
}

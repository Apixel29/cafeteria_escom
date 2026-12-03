import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_routes.dart';

/// Pantalla posterior al enlace de confirmación de Supabase.
/// Muestra éxito solo cuando hay un usuario autenticado cuyo correo
/// está marcado como verificado por Supabase.
class EmailConfirmedScreen extends StatelessWidget {
  const EmailConfirmedScreen({super.key});

  static const Color _azul = Color(0xFF174B83);
  static const Color _fondo = Color(0xFFF5F9FD);

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = snapshot.data?.session?.user ?? auth.currentUser;
        final correoConfirmado = user?.emailConfirmedAt != null;

        return Scaffold(
          backgroundColor: _fondo,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 108,
                      height: 108,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE4EFF9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        correoConfirmado
                            ? Icons.verified_rounded
                            : Icons.mark_email_unread_outlined,
                        size: 58,
                        color: _azul,
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'CafeterIA ESCOM',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: _azul,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      correoConfirmado
                          ? '¡Correo confirmado!'
                          : 'Verifica tu correo',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B2B40),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      correoConfirmado
                          ? 'Tu cuenta ya está verificada. ¡Bienvenido a CafeterIA ESCOM!'
                          : 'Aún no podemos comprobar la confirmación en esta aplicación. '
                              'Abre el enlace desde el dispositivo donde instalaste CafeterIA '
                              'o inicia sesión con tu cuenta verificada.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        height: 1.5,
                        fontSize: 15,
                        color: Color(0xFF5D6D7B),
                      ),
                    ),
                    const SizedBox(height: 36),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () => context.go(
                          correoConfirmado
                              ? AppRoutes.home
                              : AppRoutes.login,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _azul,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          correoConfirmado
                              ? 'Entrar a CafeterIA'
                              : 'Ir a iniciar sesión',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

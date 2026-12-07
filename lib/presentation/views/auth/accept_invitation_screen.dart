import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_colors.dart';

class AcceptInvitationScreen extends StatefulWidget {
  const AcceptInvitationScreen({super.key});

  @override
  State<AcceptInvitationScreen> createState() => _AcceptInvitationScreenState();
}

class _AcceptInvitationScreenState extends State<AcceptInvitationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _correoController = TextEditingController();
  final _codigoController = TextEditingController();

  bool _verificando = false;

  @override
  void dispose() {
    _correoController.dispose();
    _codigoController.dispose();
    super.dispose();
  }

  void _mensaje(String mensaje) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: AppColors.error,
      ),
    );
  }

  Future<void> _verificarInvitacion() async {
    if (_verificando || !_formKey.currentState!.validate()) {
      return;
    }

    final auth = Supabase.instance.client.auth;

    // No reemplazar una sesión que ya está activa.
    if (auth.currentSession != null) {
      _mensaje(
        'Cierra tu sesión antes de aceptar una invitación.',
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() => _verificando = true);

    try {
      final respuesta = await auth.verifyOTP(
        email: _correoController.text.trim().toLowerCase(),
        token: _codigoController.text.trim(),
        type: OtpType.invite,
      );

      final usuario = respuesta.user;
      final sesion = respuesta.session;

      if (usuario == null ||
          sesion == null ||
          auth.currentUser?.id != usuario.id) {
        throw const AuthException(
          'No se pudo verificar la invitación.',
        );
      }

      if (!mounted) return;

      context.go(
        AppRoutes.activateAccount,
        extra: usuario.id,
      );
    } on AuthException {
      _mensaje(
        'No se pudo verificar el código. '
        'Comprueba tu correo y que la invitación siga vigente.',
      );
    } catch (_) {
      _mensaje(
        'No se pudo aceptar la invitación. '
        'Inténtalo nuevamente.',
      );
    } finally {
      if (mounted) {
        setState(() => _verificando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return PopScope(
      canPop: !_verificando,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Aceptar invitación'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Icon(
                    Icons.mark_email_read_outlined,
                    size: 80,
                    color: AppColors.primaryOf(context),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '¡Te damos la bienvenida!',
                    textAlign: TextAlign.center,
                    style: tema.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Ingresa el correo electrónico y el '
                    'código que recibiste en tu invitación '
                    'a CafeterIA ESCOM.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _correoController,
                    enabled: !_verificando,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (valor) {
                      final correo = valor?.trim() ?? '';

                      if (!RegExp(
                        r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                      ).hasMatch(correo)) {
                        return 'Ingresa un correo válido';
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _codigoController,
                    enabled: !_verificando,
                    keyboardType: TextInputType.number,
                    autofillHints: const [
                      AutofillHints.oneTimeCode,
                    ],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(8),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Código de invitación',
                      hintText: '00000000',
                      prefixIcon: Icon(Icons.pin_outlined),
                    ),
                    validator: (valor) {
                      if (valor == null || valor.length != 8) {
                        return 'Ingresa los 8 dígitos';
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  Card(
                    elevation: 0,
                    color: tema.colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: tema.colorScheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Después de verificar tu código '
                              'podrás establecer tu contraseña.',
                              style: TextStyle(
                                color: tema.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _verificando ? null : _verificarInvitacion,
                    icon: _verificando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(
                            Icons.verified_user_outlined,
                          ),
                    label: Text(
                      _verificando ? 'Verificando...' : 'Verificar invitación',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed:
                        _verificando ? null : () => context.go(AppRoutes.login),
                    child: const Text(
                      'Volver al inicio de sesión',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

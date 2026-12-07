import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String? usuarioInvitadoId;

  const ResetPasswordScreen({
    super.key,
    this.usuarioInvitadoId,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _saving = false;
  bool _obscurePassword = true;
  bool get _esInvitacion => widget.usuarioInvitadoId != null;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _savePassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      final auth = Supabase.instance.client.auth;

      if (auth.currentSession == null) {
        throw const AuthException(
          'El enlace expiró. Solicita uno nuevo.',
        );
      }
      if (_esInvitacion && auth.currentUser?.id != widget.usuarioInvitadoId) {
        throw const AuthException(
          'La sesión no corresponde a la cuenta invitada.',
        );
      }

      await auth.updateUser(
        UserAttributes(
          password: _passwordController.text,
        ),
      );

      // Terminamos la sesión de recuperación para que
      // el usuario entre con su contraseña nueva.
      await auth.signOut();

      if (!mounted) return;

      context.go(AppRoutes.login);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Contraseña actualizada. Inicia sesión nuevamente.',
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.error,
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo actualizar la contraseña.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _esInvitacion ? 'Activar cuenta' : 'Recuperar contraseña',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 30),
                Icon(
                  Icons.lock_reset,
                  size: 76,
                  color: AppColors.primaryOf(context),
                ),
                const SizedBox(height: 20),
                Text(
                  _esInvitacion
                      ? '¡Bienvenido a CafeterIA ESCOM!'
                      : 'Crea tu nueva contraseña',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  _esInvitacion
                      ? 'Establece tu contraseña para comenzar a utilizar tu cuenta.'
                      : 'Ingresa una contraseña nueva y confírmala.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  enabled: !_saving,
                  decoration: InputDecoration(
                    labelText: 'Nueva contraseña',
                    prefixIcon: const Icon(
                      Icons.lock_outline,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility
                            : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.length < 8) {
                      return 'Usa al menos 8 caracteres';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _confirmController,
                  obscureText: _obscurePassword,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Confirmar contraseña',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  validator: (value) {
                    if (value != _passwordController.text) {
                      return 'Las contraseñas no coinciden';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _saving ? null : _savePassword,
                  child: _saving
                      ? const CircularProgressIndicator()
                      : Text(
                          _esInvitacion
                              ? 'Activar mi cuenta'
                              : 'Guardar nueva contraseña',
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

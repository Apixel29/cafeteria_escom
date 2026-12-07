import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/services/notification_service.dart';
import '../../viewmodels/auth_viewmodel.dart';

/// Perfil público del usuario.
/// El identificador y el rol NO se muestran en la interfaz.
/// El rol continúa existiendo internamente para autorizar acciones con RLS.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late Future<Map<String, dynamic>?> _profileFuture;
  bool _esCliente = false;
  bool _sugerenciasActivas = true;
  bool _actualizandoSugerencias = false;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
    _cargarPreferenciasNotificaciones();
  }

  Future<void> _cargarPreferenciasNotificaciones() async {
    final authUser = Supabase.instance.client.auth.currentUser;
    if (authUser == null) return;
    try {
      final rolRow = await Supabase.instance.client
          .from('user_roles')
          .select('rol')
          .eq('user_id', authUser.id)
          .maybeSingle();
      final esCliente = rolRow?['rol'] == 'cliente';
      final activas =
          await NotificationService.instance.estanSugerenciasActivas();
      if (!mounted) return;
      setState(() {
        _esCliente = esCliente;
        _sugerenciasActivas = activas;
      });
    } catch (_) {}
  }

  Future<void> _cambiarSugerencias(bool valor) async {
    if (_actualizandoSugerencias) return;
    setState(() {
      _actualizandoSugerencias = true;
      _sugerenciasActivas = valor;
    });
    try {
      await NotificationService.instance.setSugerenciasActivas(valor);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            valor
                ? 'Sugerencias de pedidos activadas.'
                : 'Sugerencias de pedidos desactivadas.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _actualizandoSugerencias = false);
      }
    }
  }

  Future<Map<String, dynamic>?> _loadProfile() async {
    final authUser = Supabase.instance.client.auth.currentUser;
    if (authUser == null) return null;
    return Supabase.instance.client
        .from('profiles')
        .select('nombre, apellidos, avatar_url, created_at, fecha_nacimiento')
        .eq('id', authUser.id)
        .maybeSingle();
  }

  Future<void> _openEditProfile() async {
    await context.push(AppRoutes.editProfile);
    if (mounted) {
      setState(() => _profileFuture = _loadProfile());
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Quieres salir de CafeterIA ESCOM?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authViewModelProvider.notifier).logout();
    if (mounted) context.go(AppRoutes.login);
  }

  Future<void> _requestReset(String email) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restablecer contraseña'),
        content: Text('¿Enviar un correo de recuperación a $email?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final success =
        await ref.read(authViewModelProvider.notifier).sendPasswordReset(email);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success
            ? 'Solicitud enviada. Revisa tu correo.'
            : 'No fue posible enviar el correo de recuperación.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tomamos la identidad exclusivamente de la sesión auténtica de Supabase.
    // Así evitamos mostrar usuarios simulados o la cuenta anterior en caché.
    final authUser = Supabase.instance.client.auth.currentUser;
    if (authUser == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Inicia sesión para consultar tu perfil.'),
        ),
      );
    }

    final meta = authUser.userMetadata ?? <String, dynamic>{};
    final actualEmail = authUser.email ?? '';

    return FutureBuilder<Map<String, dynamic>?>(
      future: _profileFuture,
      builder: (context, snapshot) {
        final profile = snapshot.data;
        String obtenerTexto(dynamic valor) {
          return (valor ?? '').toString().trim();
        }

        final nombre = obtenerTexto(
          profile?['nombre'] ?? meta['nombre'] ?? meta['given_name'],
        );

        final apellidos = obtenerTexto(
          profile?['apellidos'] ?? meta['apellidos'] ?? meta['family_name'],
        );

        final nombreGoogle = obtenerTexto(
          meta['full_name'] ?? meta['name'],
        );

        final nombreDelPerfil =
            [nombre, apellidos].where((parte) => parte.isNotEmpty).join(' ');

        final fullName =
            nombreGoogle.isNotEmpty && (nombre.isEmpty || apellidos.isEmpty)
                ? nombreGoogle
                : nombreDelPerfil;
        final avatarUrl = (profile?['avatar_url'] ?? meta['avatar_url'] ?? '')
            .toString()
            .trim();
        final createdAt = DateTime.tryParse(
          (profile?['created_at'] ?? authUser.createdAt).toString(),
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: AppColors.primaryLight,
                        backgroundImage: avatarUrl.startsWith('https://')
                            ? NetworkImage(avatarUrl)
                            : null,
                        child: !avatarUrl.startsWith('https://')
                            ? const Icon(Icons.person_outline,
                                size: 54, color: Colors.white)
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        fullName.isNotEmpty
                            ? fullName
                            : snapshot.connectionState ==
                                    ConnectionState.waiting
                                ? 'Cargando perfil...'
                                : 'Completa tu perfil',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimaryOf(context),
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        actualEmail.isNotEmpty
                            ? actualEmail
                            : 'Correo no disponible',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      if (snapshot.hasError) ...[
                        const SizedBox(height: 8),
                        Text(
                          'No pudimos consultar el perfil. Mostramos los datos de tu cuenta.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.warningOf(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    if (profile?['fecha_nacimiento'] != null) ...[
                      ListTile(
                        leading: Icon(Icons.cake_outlined,
                            color: AppColors.primaryOf(context)),
                        title: const Text('Fecha de nacimiento'),
                        subtitle: Text(DateFormat('dd/MM/yyyy').format(
                            DateTime.parse(
                                profile!['fecha_nacimiento'].toString()))),
                      ),
                      const Divider(height: 1),
                    ],
                    if (createdAt != null) ...[
                      ListTile(
                        leading: Icon(Icons.calendar_today_outlined,
                            color: AppColors.primaryOf(context)),
                        title: const Text('Fecha de registro'),
                        subtitle:
                            Text(DateFormat('dd/MM/yyyy').format(createdAt)),
                      ),
                      const Divider(height: 1),
                    ],
                    ListTile(
                      leading: Icon(Icons.edit_outlined,
                          color: AppColors.primaryOf(context)),
                      title: const Text('Editar perfil y fotografía'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openEditProfile,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.lock_reset_outlined,
                          color: AppColors.primaryOf(context)),
                      title: const Text('Restablecer contraseña'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: actualEmail.isEmpty
                          ? null
                          : () => _requestReset(actualEmail),
                    ),
                    if (_esCliente) ...[
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.primaryOf(context),
                        ),
                        title: const Text('Sugerencias y antojos'),
                        subtitle: const Text(
                          'Recibe recordatorios aleatorios para pedir entre clases',
                        ),
                        value: _sugerenciasActivas,
                        onChanged: _actualizandoSugerencias
                            ? null
                            : _cambiarSugerencias,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout_outlined),
                  label: const Text('Cerrar sesión'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorOf(context),
                    side: BorderSide(color: AppColors.errorOf(context)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

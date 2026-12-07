import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../widgets/notification_bell.dart';
import 'admin_users_screen.dart';
import 'admin_products_screen.dart';
import '../staff/delivery_qr_scanner_screen.dart';
import '../staff/staff_home_screen.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  late Future<_ResumenAdmin> _resumenFuture;

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _resumenFuture = _consultarResumen();
  }

  // Consultar los datos reales de Supabase.
  Future<int> _contarUsuarios() async {
    final datos = await _supabase.rpc(
      'admin_listar_usuarios_detalle',
    );

    if (datos is! List) {
      throw StateError('Respuesta de usuarios no válida');
    }

    return datos.length;
  }

  Future<_ResumenAdmin> _consultarResumen() async {
    final resultados = await Future.wait<int>([
      _contarUsuarios(),
      _supabase.from('productos').count(CountOption.exact),
      _supabase.from('pedidos').count(CountOption.exact),
    ]);

    return _ResumenAdmin(
      usuarios: resultados[0],
      productos: resultados[1],
      pedidos: resultados[2],
    );
  }

  Future<void> _recargar() async {
    if (!mounted) return;

    final consulta = _consultarResumen();

    setState(() {
      _resumenFuture = consulta;
    });

    try {
      await consulta;
    } catch (_) {
      // FutureBuilder mostrará el error.
    }
  }

  Future<void> _cerrarSesion() async {
    try {
      await ref.read(authViewModelProvider.notifier).logout();

      if (mounted) context.go('/login');
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo cerrar sesión.'),
        ),
      );
    }
  }

  Future<void> _abrirModulo(Widget pantalla) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => pantalla,
      ),
    );

    if (mounted) await _recargar();
  }

  Future<void> _abrirEscaner() async {
    final confirmado = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const DeliveryQrScannerScreen(),
      ),
    );

    if (!mounted) return;

    if (confirmado == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Entrega confirmada. Pedido entregado.',
          ),
          backgroundColor: AppColors.success,
        ),
      );

      await _recargar();
    }
  }

  Widget _indicador({
    required IconData icono,
    required String titulo,
    required String valor,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AppColors.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: AppColors.dividerOf(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icono,
                    size: 20,
                    color: color,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        valor,
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjetaModulo({
    required IconData icono,
    required String titulo,
    required String descripcion,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: AppColors.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: AppColors.dividerOf(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 8,
        ),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icono,
            color: color,
            size: 25,
          ),
        ),
        title: Text(
          titulo,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            descripcion,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
        ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final oscuro = AppColors.isDark(context);
    final primario = AppColors.primaryOf(context);

    final azul = oscuro ? const Color(0xFF93B4FF) : const Color(0xFF2563EB);

    final naranja = oscuro ? const Color(0xFFFFB86B) : const Color(0xFFC26400);

    final verde = oscuro ? const Color(0xFF86EFAC) : const Color(0xFF15803D);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel del administrador'),
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: 'Mi perfil',
            onPressed: () => context.push('/profile'),
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _recargar,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: _cerrarSesion,
            icon: const Icon(Icons.logout_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Escanear QR de entrega',
        onPressed: _abrirEscaner,
        backgroundColor:
            oscuro ? AppColors.primaryContainerDark : AppColors.primary,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: const Icon(Icons.qr_code_scanner),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _recargar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              16,
              18,
              16,
              96,
            ),
            children: [
              Text(
                '¡Bienvenido, administrador!',
                style: tema.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Gestiona CafeterIA ESCOM',
                style: tema.textTheme.bodyMedium?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),

              // Resumen general.
              Text(
                'Resumen general',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              FutureBuilder<_ResumenAdmin>(
                future: _resumenFuture,
                builder: (context, snapshot) {
                  final resumen = snapshot.data;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _indicador(
                              icono: Icons.people_outline,
                              titulo: 'Usuarios',
                              valor: resumen?.usuarios.toString() ?? '—',
                              color: azul,
                              onTap: () => _abrirModulo(
                                const AdminUsersScreen(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _indicador(
                              icono: Icons.inventory_2_outlined,
                              titulo: 'Productos',
                              valor: resumen?.productos.toString() ?? '—',
                              color: primario,
                              onTap: () => _abrirModulo(
                                const AdminProductsScreen(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _indicador(
                              icono: Icons.receipt_long_outlined,
                              titulo: 'Pedidos',
                              valor: resumen?.pedidos.toString() ?? '—',
                              color: verde,
                              onTap: () => _abrirModulo(
                                const StaffHomeScreen(
                                  esAdministrador: true,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (snapshot.connectionState ==
                          ConnectionState.waiting) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(
                          minHeight: 2,
                        ),
                      ],
                      if (snapshot.hasError) ...[
                        const SizedBox(height: 8),
                        Text(
                          'No se pudo actualizar el resumen.',
                          style: TextStyle(
                            color: tema.colorScheme.error,
                            fontSize: 12,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _recargar,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar'),
                        ),
                      ],
                    ],
                  );
                },
              ),

              const SizedBox(height: 24),

              Text(
                'Administración',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              _tarjetaModulo(
                icono: Icons.people_outline,
                titulo: 'Usuarios y personal',
                descripcion: 'Gestionar cuentas y permisos',
                color: azul,
                onTap: () => _abrirModulo(
                  const AdminUsersScreen(),
                ),
              ),

              _tarjetaModulo(
                icono: Icons.restaurant_menu_outlined,
                titulo: 'Productos e inventario',
                descripcion: 'Catálogo, precios y existencias',
                color: primario,
                onTap: () => _abrirModulo(
                  const AdminProductsScreen(),
                ),
              ),

              _tarjetaModulo(
                icono: Icons.receipt_long_outlined,
                titulo: 'Pedidos y entregas',
                descripcion: 'Seguimiento de pedidos',
                color: naranja,
                onTap: () => _abrirModulo(
                  const StaffHomeScreen(
                    esAdministrador: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResumenAdmin {
  final int usuarios;
  final int productos;
  final int pedidos;

  const _ResumenAdmin({
    required this.usuarios,
    required this.productos,
    required this.pedidos,
  });
}

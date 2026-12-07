import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../viewmodels/auth_viewmodel.dart';
import 'admin_users_screen.dart';
import 'admin_products_screen.dart';
import '../staff/delivery_qr_scanner_screen.dart';
import '../staff/staff_home_screen.dart';

/// Panel inicial de gestión. La consulta de usuarios ya es real;
/// productos e inventario funcionan desde Supabase; pedidos aun pendientes.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  Future<void> _cerrarSesion(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(authViewModelProvider.notifier).logout();
      if (context.mounted) context.go('/login');
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cerrar sesión.')),
      );
    }
  }

  Future<void> _abrirEscaner(BuildContext context) async {
    final confirmado = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const DeliveryQrScannerScreen(),
      ),
    );
    if (!context.mounted) return;
    if (confirmado == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrega confirmada. Pedido completado.'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de CafeterIA'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => _cerrarSesion(context, ref),
            icon: const Icon(Icons.logout_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Escanear QR de entrega',
        onPressed: () => _abrirEscaner(context),
        backgroundColor: AppColors.isDark(context)
            ? AppColors.primaryContainerDark
            : AppColors.primary,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: const Icon(Icons.qr_code_scanner),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    AppColors.primaryDark,
                    AppColors.primary,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.dashboard_customize_outlined,
                      size: 36, color: Colors.white),
                  SizedBox(height: 10),
                  Text('Panel del administrador',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      )),
                  SizedBox(height: 6),
                  Text('Gestión de usuarios, productos, inventario y pedidos.',
                      style: TextStyle(color: Colors.white)),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text('Herramientas de gestión',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Usuarios, productos y pedidos conectados a Supabase.'),
            const SizedBox(height: 14),
            ..._sections.map((section) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    color: AppColors.surfaceOf(context),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: AppColors.dividerOf(context),
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primaryOf(context)
                            .withValues(alpha: 0.14),
                        child: Icon(
                          section.icon,
                          color: AppColors.primaryOf(context),
                        ),
                      ),
                      title: Text(section.title,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(section.subtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => section.id == 'usuarios'
                              ? const AdminUsersScreen()
                              : section.id == 'productos'
                                  ? const AdminProductsScreen()
                                  : section.id == 'pedidos'
                                      ? const StaffHomeScreen(
                                          esAdministrador: true)
                                      : _AdminSectionScreen(section: section),
                        ),
                      ),
                    ),
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class _SectionData {
  final String id;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<String> nextTasks;

  const _SectionData({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.nextTasks,
  });
}

const _sections = <_SectionData>[
  _SectionData(
    id: 'usuarios',
    icon: Icons.people_outline,
    title: 'Usuarios y personal',
    subtitle: 'Consultar cuentas registradas',
    nextTasks: [
      'Consultar usuarios autorizados desde Supabase',
      'Gestionar el personal de la cafetería',
      'Registrar y auditar los cambios de acceso',
    ],
  ),
  _SectionData(
    id: 'productos',
    icon: Icons.restaurant_menu_outlined,
    title: 'Productos e inventario',
    subtitle: 'Catálogo, precios y disponibilidad',
    nextTasks: [
      'Agregar y editar productos',
      'Actualizar precios y existencias',
      'Activar o desactivar productos agotados',
    ],
  ),
  _SectionData(
    id: 'pedidos',
    icon: Icons.receipt_long_outlined,
    title: 'Pedidos y entregas',
    subtitle: 'Seguimiento de recolecciones y salones',
    nextTasks: [
      'Consultar pedidos pendientes y completados',
      'Distinguir recolección y entrega a salón',
      'Revisar cancelaciones y motivos',
    ],
  ),
];

class _AdminSectionScreen extends StatelessWidget {
  final _SectionData section;

  const _AdminSectionScreen({required this.section});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(section.title)),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Icon(section.icon, size: 52, color: AppColors.primaryOf(context)),
          const SizedBox(height: 14),
          Text(section.subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 18),
          const Text('Funciones que implementaremos en este módulo:',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          ...section.nextTasks.map((task) => ListTile(
                leading: Icon(Icons.check_circle_outline,
                    color: AppColors.primaryOf(context)),
                title: Text(task),
              )),
          const SizedBox(height: 12),
          const Text('Este módulo aún no modifica datos de Supabase.',
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

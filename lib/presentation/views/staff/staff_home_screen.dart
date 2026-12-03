import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../viewmodels/auth_viewmodel.dart';

/// Pantalla inicial para la operacion diaria, antes de conectar pedidos.
class StaffHomeScreen extends ConsumerWidget {
  const StaffHomeScreen({super.key});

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const tasks = <(IconData, String, String)>[
      (Icons.schedule_outlined, 'Pedidos pendientes', 'Por preparar y confirmar'),
      (Icons.shopping_bag_outlined, 'Recolecciones', 'Pedidos para recoger en barra'),
      (Icons.meeting_room_outlined, 'Entregas a salón', 'Pedidos con ubicación de entrega'),
      (Icons.qr_code_scanner_outlined, 'Confirmar entrega', 'Escanear código QR'),
      (Icons.cancel_outlined, 'Cancelar pedido', 'Solicitar un motivo obligatorio'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos de la cafetería'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => _cerrarSesion(context, ref),
            icon: const Icon(Icons.logout_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Operación diaria',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
          const SizedBox(height: 8),
          const Text('Esta pantalla se conectará al registro de pedidos en la siguiente etapa.'),
          const SizedBox(height: 18),
          for (final task in tasks)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: Icon(task.$1, color: AppColors.primary),
                title: Text(task.$2),
                subtitle: Text(task.$3),
                trailing: const Icon(Icons.lock_clock_outlined),
              ),
            ),
        ],
      ),
    );
  }
}

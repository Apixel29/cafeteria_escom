import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../viewmodels/cart_viewmodel.dart';

/// Carrito de cliente y confirmacion de pedido real en Supabase.
/// Nunca envia precios ni totales: PostgreSQL los obtiene del catalogo.
class CartScreen extends ConsumerStatefulWidget {
  final VoidCallback? onPedidoCreado;
  const CartScreen({super.key, this.onPedidoCreado});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _salonController = TextEditingController();
  String _tipoEntrega = 'pickup';
  bool _guardando = false;

  @override
  void dispose() {
    _salonController.dispose();
    super.dispose();
  }

  Future<void> _crearPedido() async {
    if (_guardando) return;
    final carrito = ref.read(cartViewModelProvider);
    if (carrito.estaVacio) return;
    final salon = _salonController.text.trim();
    if (_tipoEntrega == 'salon' && (salon.length < 2 || salon.length > 80)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un salón válido (2 a 80 caracteres).')),
      );
      return;
    }
    if (Supabase.instance.client.auth.currentSession == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inicia sesión para confirmar el pedido.')),
      );
      return;
    }

    setState(() { _guardando = true; });
    try {
      await Supabase.instance.client.rpc('crear_pedido', params: {
        'p_tipo_entrega': _tipoEntrega,
        'p_salon': _tipoEntrega == 'salon' ? salon : null,
        'p_items': carrito.items.map((item) => {
          'id': item.producto.id,
          'cantidad': item.cantidad,
        }).toList(),
      });
      if (!mounted) return;
      ref.read(cartViewModelProvider.notifier).limpiar();
      _salonController.clear();
      setState(() { _tipoEntrega = 'pickup'; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Pedido registrado! Consulta su estado en Mis pedidos.'),
          backgroundColor: AppColors.success,
        ),
      );
      widget.onPedidoCreado?.call();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo confirmar: ${e.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo registrar el pedido. Revisa tu conexión.')),
      );
    } finally {
      if (mounted) setState(() { _guardando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final carrito = ref.watch(cartViewModelProvider);
    if (carrito.estaVacio) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shopping_bag_outlined, size: 64, color: AppColors.primary),
              SizedBox(height: 14),
              Text('Tu carrito está vacío', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              SizedBox(height: 8),
              Text('Elige alimentos en el menú para comenzar.', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Tu pedido', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        for (final item in carrito.items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppColors.surfaceVariant,
                    child: Icon(Icons.restaurant_menu, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.producto.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('\$${item.subtotal.toStringAsFixed(2)} MXN',
                          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                    ],
                  )),
                  IconButton(
                    tooltip: 'Quitar una unidad',
                    onPressed: _guardando ? null : () => ref.read(cartViewModelProvider.notifier)
                        .cambiarCantidad(item.producto.id, item.cantidad - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${item.cantidad}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(
                    tooltip: 'Agregar una unidad',
                    onPressed: _guardando || item.cantidad >= item.producto.stock
                        ? null
                        : () => ref.read(cartViewModelProvider.notifier)
                            .cambiarCantidad(item.producto.id, item.cantidad + 1),
                    icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 18),
        Text('¿Cómo recibirás tu pedido?', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        ListTile(
          enabled: !_guardando,
          leading: Icon(_tipoEntrega == 'pickup'
              ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: AppColors.primary),
          title: const Text('Recoger en cafetería'),
          subtitle: const Text('Pickup: pasa a recogerlo cuando esté listo.'),
          onTap: _guardando ? null : () => setState(() { _tipoEntrega = 'pickup'; }),
        ),
        ListTile(
          enabled: !_guardando,
          leading: Icon(_tipoEntrega == 'salon'
              ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: AppColors.primary),
          title: const Text('Entrega al salón'),
          subtitle: const Text('Indica el salón para recibir tu pedido.'),
          onTap: _guardando ? null : () => setState(() { _tipoEntrega = 'salon'; }),
        ),
        if (_tipoEntrega == 'salon')
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: TextField(
              controller: _salonController,
              enabled: !_guardando,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Salón de entrega',
                hintText: 'Por ejemplo: laboratorio 2101',
                prefixIcon: Icon(Icons.meeting_room_outlined),
              ),
            ),
          ),
        const Divider(height: 30),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Total estimado', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          Text('\$${carrito.totalEstimado.toStringAsFixed(2)} MXN',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: AppColors.primary)),
        ]),
        const SizedBox(height: 6),
        const Text('Supabase confirma los precios y las existencias al registrar el pedido.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: _guardando ? null : _crearPedido,
          icon: _guardando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.check_circle_outline),
          label: Text(_guardando ? 'Registrando...' : 'Confirmar pedido'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

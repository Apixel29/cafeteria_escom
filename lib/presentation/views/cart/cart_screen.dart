import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/salon_validator.dart';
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
  bool _intentoConfirmar = false;

  @override
  void dispose() {
    _salonController.dispose();
    super.dispose();
  }

  Future<void> _crearPedido() async {
    if (_guardando) return;
    final carrito = ref.read(cartViewModelProvider);
    if (carrito.estaVacio) return;
    final salon = SalonValidator.normalizar(_salonController.text);
    if (_tipoEntrega == 'salon') {
      final errorSalon = SalonValidator.validar(salon);
      if (errorSalon != null) {
        setState(() {
          _intentoConfirmar = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorSalon),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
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
      setState(() {
        _tipoEntrega = 'pickup';
        _intentoConfirmar = false;
      });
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
    final primary = AppColors.primaryOf(context);
    if (carrito.estaVacio) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shopping_bag_outlined, size: 64, color: primary),
              const SizedBox(height: 14),
              const Text('Tu carrito está vacío', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 8),
              const Text('Elige alimentos en el menú para comenzar.', textAlign: TextAlign.center),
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
                  CircleAvatar(
                    backgroundColor: AppColors.surfaceVariantOf(context),
                    child: Icon(Icons.restaurant_menu, color: primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.producto.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('\$${item.subtotal.toStringAsFixed(2)} MXN',
                          style: TextStyle(color: primary, fontWeight: FontWeight.w600)),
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
                    icon: Icon(Icons.add_circle_outline, color: primary),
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
              color: primary),
          title: const Text('Recoger en cafetería'),
          subtitle: const Text('Pickup: pasa a recogerlo cuando esté listo.'),
          onTap: _guardando ? null : () => setState(() { _tipoEntrega = 'pickup'; }),
        ),
        ListTile(
          enabled: !_guardando,
          leading: Icon(_tipoEntrega == 'salon'
              ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: primary),
          title: const Text('Entrega al salón'),
          subtitle: const Text('Indica el salón para recibir tu pedido.'),
          onTap: _guardando ? null : () => setState(() { _tipoEntrega = 'salon'; }),
        ),
        if (_tipoEntrega == 'salon')
          Builder(
            builder: (context) {
              final textoSalon = _salonController.text.trim();
              final errorSalon = (_intentoConfirmar || textoSalon.isNotEmpty)
                  ? SalonValidator.validar(textoSalon)
                  : null;
              final descripcionSalon = SalonValidator.describir(textoSalon);
              return Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _salonController,
                      enabled: !_guardando,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Salón de entrega (4 dígitos)',
                        hintText: 'Ej. 2105',
                        helperText: descripcionSalon == null
                            ? 'Edificios 1000-4000 · Pisos 000-200 · Salones 01-13'
                            : null,
                        errorText: errorSalon,
                        errorMaxLines: 2,
                        prefixIcon: const Icon(Icons.meeting_room_outlined),
                        suffixIcon: descripcionSalon != null
                            ? Icon(
                                Icons.check_circle,
                                color: AppColors.successOf(context),
                              )
                            : null,
                      ),
                    ),
                    if (descripcionSalon != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, top: 2),
                        child: Text(
                          descripcionSalon,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.successOf(context),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        const Divider(height: 30),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Total estimado', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          Text('\$${carrito.totalEstimado.toStringAsFixed(2)} MXN',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: primary)),
        ]),
        const SizedBox(height: 6),
        Text('Supabase confirma los precios y las existencias al registrar el pedido.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context))),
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

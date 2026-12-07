import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_input_formatter.dart';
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
  final _pagoConController = TextEditingController();
  String _tipoEntrega = 'pickup';
  String _metodoPago = 'efectivo';
  bool _guardando = false;
  bool _intentoConfirmar = false;

  @override
  void dispose() {
    _salonController.dispose();
    _pagoConController.dispose();
    super.dispose();
  }

  bool get _requierePagoCon =>
      _tipoEntrega == 'salon' && _metodoPago == 'efectivo';

  String? _validarPagoCon(double total) {
    final monto = FormatoMoneda.parsear(_pagoConController.text);
    if (monto == null || monto <= 0) {
      return 'Indica con cuánto efectivo pagarás para llevar cambio.';
    }
    if (monto < total) {
      return 'Debe ser al menos \$${FormatoMoneda.formatear(total)} MXN.';
    }
    return null;
  }

  List<int> _montosRapidos(double total) {
    final candidatos = <int>[
      total.ceil(),
      50,
      100,
      200,
      500,
      1000,
    ];
    final validos = <int>{};
    for (final c in candidatos) {
      if (c >= total && validos.length < 4) {
        validos.add(c);
      }
    }
    return validos.toList()..sort();
  }

  Future<void> _copiarCuenta() async {
    await Clipboard.setData(
      const ClipboardData(
        text: DatosTransferenciaCafeteria.numeroCuentaSinEspacios,
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Número de cuenta copiado al portapapeles.'),
      ),
    );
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

    double? pagoCon;
    if (_requierePagoCon) {
      final errorPago = _validarPagoCon(carrito.totalEstimado);
      if (errorPago != null) {
        setState(() {
          _intentoConfirmar = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorPago),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
      pagoCon = FormatoMoneda.parsear(_pagoConController.text);
    }

    if (Supabase.instance.client.auth.currentSession == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inicia sesión para confirmar el pedido.'),
        ),
      );
      return;
    }

    setState(() {
      _guardando = true;
    });
    try {
      await Supabase.instance.client.rpc('crear_pedido', params: {
        'p_tipo_entrega': _tipoEntrega,
        'p_salon': _tipoEntrega == 'salon' ? salon : null,
        'p_items': carrito.items
            .map((item) => {
                  'id': item.producto.id,
                  'cantidad': item.cantidad,
                })
            .toList(),
        'p_metodo_pago': _metodoPago,
        'p_pago_con': _requierePagoCon ? pagoCon : null,
      });
      if (!mounted) return;
      ref.read(cartViewModelProvider.notifier).limpiar();
      _salonController.clear();
      _pagoConController.clear();
      setState(() {
        _tipoEntrega = 'pickup';
        _metodoPago = 'efectivo';
        _intentoConfirmar = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('¡Pedido registrado! Consulta su estado en Mis pedidos.'),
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
        const SnackBar(
          content: Text('No se pudo registrar el pedido. Revisa tu conexión.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  Widget _opcionMetodoPago({
    required String valor,
    required String titulo,
    required String subtitulo,
    required IconData icono,
    required Color primary,
  }) {
    final seleccionado = _metodoPago == valor;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: seleccionado ? primary : AppColors.dividerOf(context),
          width: seleccionado ? 1.8 : 1,
        ),
      ),
      child: ListTile(
        enabled: !_guardando,
        leading: Icon(
          icono,
          color: seleccionado ? primary : AppColors.textSecondaryOf(context),
        ),
        title: Text(
          titulo,
          style: TextStyle(
            fontWeight: seleccionado ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        subtitle: Text(subtitulo),
        trailing: Icon(
          seleccionado
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
          color: seleccionado ? primary : AppColors.textSecondaryOf(context),
        ),
        onTap: _guardando
            ? null
            : () => setState(() {
                  _metodoPago = valor;
                }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final carrito = ref.watch(cartViewModelProvider);
    final primary = AppColors.primaryOf(context);
    final info = AppColors.infoOf(context);
    final warning = AppColors.warningOf(context);
    final success = AppColors.successOf(context);

    if (carrito.estaVacio) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shopping_bag_outlined, size: 64, color: primary),
              const SizedBox(height: 14),
              const Text(
                'Tu carrito está vacío',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 8),
              const Text(
                'Elige alimentos en el menú para comenzar.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final montoPagoCon = FormatoMoneda.parsear(_pagoConController.text);
    final errorPagoCon =
        (_intentoConfirmar || _pagoConController.text.trim().isNotEmpty)
            ? _validarPagoCon(carrito.totalEstimado)
            : null;
    final cambio = montoPagoCon != null && montoPagoCon >= carrito.totalEstimado
        ? montoPagoCon - carrito.totalEstimado
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Tu pedido',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.producto.nombre,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '\$${FormatoMoneda.formatear(item.subtotal)} MXN',
                          style: TextStyle(
                            color: primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Quitar una unidad',
                    onPressed: _guardando
                        ? null
                        : () => ref
                            .read(cartViewModelProvider.notifier)
                            .cambiarCantidad(
                              item.producto.id,
                              item.cantidad - 1,
                            ),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '${item.cantidad}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    tooltip: 'Agregar una unidad',
                    onPressed: _guardando || item.cantidad >= item.producto.stock
                        ? null
                        : () => ref
                            .read(cartViewModelProvider.notifier)
                            .cambiarCantidad(
                              item.producto.id,
                              item.cantidad + 1,
                            ),
                    icon: Icon(Icons.add_circle_outline, color: primary),
                  ),
                ],
              ),
            ),
          ),

        // ── Tipo de entrega ──────────────────────────────────────
        const SizedBox(height: 18),
        Text(
          '¿Cómo recibirás tu pedido?',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        ListTile(
          enabled: !_guardando,
          leading: Icon(
            _tipoEntrega == 'pickup'
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: primary,
          ),
          title: const Text('Recoger en cafetería'),
          subtitle: const Text('Pickup: pasa a recogerlo cuando esté listo.'),
          onTap: _guardando
              ? null
              : () => setState(() {
                    _tipoEntrega = 'pickup';
                  }),
        ),
        ListTile(
          enabled: !_guardando,
          leading: Icon(
            _tipoEntrega == 'salon'
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: primary,
          ),
          title: const Text('Entrega al salón'),
          subtitle: const Text('Indica el salón para recibir tu pedido.'),
          onTap: _guardando
              ? null
              : () => setState(() {
                    _tipoEntrega = 'salon';
                  }),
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
                            ? Icon(Icons.check_circle, color: success)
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
                            color: success,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),

        // ── Método de pago ───────────────────────────────────────
        const SizedBox(height: 18),
        Text(
          'Método de pago',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        _opcionMetodoPago(
          valor: 'efectivo',
          titulo: 'Efectivo',
          subtitulo: _tipoEntrega == 'salon'
              ? 'Paga al recibir en tu salón (indica con cuánto pagas).'
              : 'Paga directamente al recoger en cafetería.',
          icono: Icons.payments_outlined,
          primary: primary,
        ),
        _opcionMetodoPago(
          valor: 'tarjeta',
          titulo: 'Tarjeta',
          subtitulo: _tipoEntrega == 'salon'
              ? 'Cobro con terminal portátil en tu salón.'
              : 'Paga con tarjeta en caja al recoger.',
          icono: Icons.credit_card_outlined,
          primary: primary,
        ),
        _opcionMetodoPago(
          valor: 'transferencia',
          titulo: 'Transferencia bancaria',
          subtitulo: 'Transfiere y muestra tu comprobante al empleado.',
          icono: Icons.account_balance_outlined,
          primary: primary,
        ),

        // Recuadro de Transferencia
        if (_metodoPago == 'transferencia') ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: info.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: info.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance, color: info, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Datos para transferencia',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: info,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Destinatario: ${DatosTransferenciaCafeteria.destinatario}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Banco: ${DatosTransferenciaCafeteria.banco}',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Expanded(
                      child: SelectableText(
                        'Cuenta / CLABE: ${DatosTransferenciaCafeteria.numeroCuenta}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copiar número de cuenta',
                      onPressed: _copiarCuenta,
                      icon: Icon(Icons.copy_outlined, size: 22, color: info),
                    ),
                  ],
                ),
                const Divider(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.receipt_long_outlined, color: warning, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Recuerda mostrar el comprobante de transferencia al empleado al recibir tu pedido.',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        // Recuadro de Tarjeta en entrega a salón
        if (_tipoEntrega == 'salon' && _metodoPago == 'tarjeta') ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: primary.withValues(alpha: 0.45)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.point_of_sale_outlined, color: primary, size: 24),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'El empleado llevará terminal bancaria a tu salón para realizar el cobro al entregar tu pedido.',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Apartado de "¿Con cuánto efectivo pagarás?" en entrega a salón
        if (_requierePagoCon) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariantOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.dividerOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '¿Con cuánto efectivo pagarás?',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                const SizedBox(height: 4),
                Text(
                  'Así el empleado llevará el cambio exacto hasta tu salón.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pagoConController,
                  enabled: !_guardando,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [PesosMilesInputFormatter()],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Monto con el que pagas',
                    hintText: 'Ej. 200 o 1,000',
                    prefixIcon: Icon(Icons.attach_money, color: primary),
                    suffixText: 'MXN',
                    errorText: errorPagoCon,
                    errorMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final sugerido in _montosRapidos(carrito.totalEstimado))
                      ActionChip(
                        label: Text(
                          '\$${FormatoMoneda.formatear(sugerido.toDouble(), conDecimales: false)}',
                        ),
                        onPressed: _guardando
                            ? null
                            : () {
                                final formateado = FormatoMoneda.formatear(
                                  sugerido.toDouble(),
                                  conDecimales: false,
                                );
                                _pagoConController.value = TextEditingValue(
                                  text: formateado,
                                  selection: TextSelection.collapsed(
                                    offset: formateado.length,
                                  ),
                                );
                                setState(() {});
                              },
                      ),
                  ],
                ),
                if (cambio != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.check_circle, size: 20, color: success),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          cambio == 0
                              ? 'Pago exacto (sin cambio).'
                              : 'Cambio estimado que llevará el empleado: \$${FormatoMoneda.formatear(cambio)} MXN',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: success,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],

        // ── Total y confirmación ─────────────────────────────────
        const Divider(height: 30),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Total estimado',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              '\$${FormatoMoneda.formatear(carrito.totalEstimado)} MXN',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Supabase confirma los precios y las existencias al registrar el pedido.',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textSecondaryOf(context),
          ),
        ),
        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: _guardando ? null : _crearPedido,
          icon: _guardando
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_outline),
          label: Text(_guardando ? 'Registrando...' : 'Confirmar pedido'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_input_formatter.dart';

/// Pedidos del cliente. Las politicas RLS impiden leer cuentas ajenas.
/// No se muestra el UUID ni el rol en la interfaz.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _consultar();
  }

  Future<List<Map<String, dynamic>>> _consultar() async {
    if (Supabase.instance.client.auth.currentUser == null) return [];
    final client = Supabase.instance.client;
    final filas = await client
        .from('pedidos')
        .select('id, tipo_entrega, salon, estado, metodo_pago, pago_con, total, created_at, '
            'pedido_detalles(nombre_producto, cantidad, precio_unitario, subtotal)')
        .order('created_at', ascending: false);

    // Solo se reciben los códigos de pedidos del propio cliente gracias a RLS.
    // No se usa el identificador del usuario para generar el QR.
    final codigos =
        await client.from('pedido_entrega_codigos').select('pedido_id, codigo');
    final codigoPorPedido = <String, String>{
      for (final item in codigos)
        if (item['pedido_id'] != null && item['codigo'] != null)
          item['pedido_id'].toString(): item['codigo'].toString(),
    };
    return filas.map((fila) {
      final pedido = Map<String, dynamic>.from(fila);
      pedido['codigo_qr'] = codigoPorPedido[pedido['id']?.toString()];
      return pedido;
    }).toList();
  }

  Future<void> _refrescar() async {
    final future = _consultar();
    setState(() {
      _future = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder mostrara el error y la opcion de reintentar.
    }
  }

  void _mostrarQr(String codigo) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        // Dialog evita el calculo intrinseco de AlertDialog, incompatible
        // con algunos widgets QR que usan LayoutBuilder internamente.
        final double ladoQr =
            (MediaQuery.sizeOf(ctx).width - 104).clamp(150.0, 220.0).toDouble();

        return Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.qr_code_2,
                  color: AppColors.primaryOf(ctx),
                  size: 34,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Código de entrega',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Muestra este QR al personal cuando recibas tu pedido.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(10),
                  child: SizedBox(
                    width: ladoQr,
                    height: ladoQr,
                    child: QrImageView(
                      data: 'cafeteriaescom-entrega:$codigo',
                      version: QrVersions.auto,
                      size: ladoQr,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Colors.black,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Colors.black,
                      ),
                      errorStateBuilder: (context, error) => const Center(
                        child: Text(
                          'No se pudo dibujar el QR. Intenta de nuevo.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Este código dejará de servir después de confirmar la entrega.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondaryOf(ctx),
                  ),
                ),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cerrar'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _nombreEstado(String value) {
    switch (value) {
      case 'pendiente':
        return 'Pendiente';
      case 'listo':
        return 'Listo para entrega';
      case 'completado':
        return 'Completado';
      case 'cancelado':
        return 'Cancelado';
      default:
        return 'En seguimiento';
    }
  }

  Color _colorEstado(BuildContext context, String estado) {
    switch (estado) {
      case 'completado':
        return AppColors.successOf(context);
      case 'cancelado':
        return AppColors.errorOf(context);
      case 'listo':
        return AppColors.primaryOf(context);
      default:
        return AppColors.warningOf(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
              child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.wifi_off_outlined,
                  size: 54, color: AppColors.primaryOf(context)),
              const SizedBox(height: 12),
              const Text('No pudimos consultar tus pedidos.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                  onPressed: _refrescar,
                  child: const Text('Volver a intentar')),
            ]),
          ));
        }
        final pedidos = snapshot.data ?? [];
        if (pedidos.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refrescar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 140),
                Icon(Icons.receipt_long_outlined,
                    size: 66, color: AppColors.primaryOf(context)),
                const SizedBox(height: 14),
                const Center(
                    child: Text('Todavía no tienes pedidos',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 17))),
                const SizedBox(height: 8),
                const Center(
                    child:
                        Text('Agrega algo al carrito y confirma tu pedido.')),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _refrescar,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount: pedidos.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final p = pedidos[index];
              final estado = p['estado']?.toString() ?? '';
              final tipo = p['tipo_entrega']?.toString() ?? '';
              final fecha =
                  DateTime.tryParse(p['created_at']?.toString() ?? '');
              final items = (p['pedido_detalles'] as List<dynamic>? ?? []);
              final valorTotal = p['total'];
              final total = valorTotal is num
                  ? valorTotal.toDouble()
                  : double.tryParse(valorTotal?.toString() ?? '') ?? 0.0;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text(
                            tipo == 'pickup'
                                ? 'Recoger en cafetería'
                                : 'Entrega al salón',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16),
                          )),
                          Container(
                            decoration: BoxDecoration(
                              color: _colorEstado(context, estado)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 5),
                            child: Text(_nombreEstado(estado),
                                style: TextStyle(
                                    color: _colorEstado(context, estado),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ]),
                        if (tipo == 'salon') ...[
                          const SizedBox(height: 4),
                          Text('Salón: ${p['salon'] ?? ''}'),
                        ],
                        if (fecha != null) ...[
                          const SizedBox(height: 4),
                          Text(
                              DateFormat('dd/MM/yyyy HH:mm')
                                  .format(fecha.toLocal()),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondaryOf(context))),
                        ],
                        const Divider(height: 20),
                        for (final detalle in items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                                '${detalle['cantidad'] ?? 0} × ${detalle['nombre_producto'] ?? 'Producto'}'),
                          ),
                        const SizedBox(height: 6),
                        Text('Total: \$${FormatoMoneda.formatear(total)} MXN',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryOf(context))),
                        Builder(
                          builder: (context) {
                            final metodo =
                                p['metodo_pago']?.toString() ?? 'efectivo';
                            final pagoConVal = p['pago_con'];
                            final pagoCon = pagoConVal is num
                                ? pagoConVal.toDouble()
                                : double.tryParse(pagoConVal?.toString() ?? '');
                            final detallePago = switch (metodo) {
                              'transferencia' =>
                                'Transferencia · Mostrar comprobante al empleado',
                              'tarjeta' => tipo == 'salon'
                                  ? 'Tarjeta · El empleado llevará terminal'
                                  : 'Tarjeta',
                              _ => (tipo == 'salon' && pagoCon != null)
                                  ? 'Efectivo · Pagas con \$${FormatoMoneda.formatear(pagoCon)} (cambio \$${FormatoMoneda.formatear((pagoCon - total).clamp(0, double.infinity))})'
                                  : 'Efectivo',
                            };
                            final iconoPago = switch (metodo) {
                              'tarjeta' => Icons.credit_card_outlined,
                              'transferencia' => Icons.account_balance_outlined,
                              _ => Icons.payments_outlined,
                            };
                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(top: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceVariantOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.dividerOf(context),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    iconoPago,
                                    size: 20,
                                    color: AppColors.primaryOf(context),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Pago: $detallePago',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: AppColors.textPrimaryOf(context),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        if (estado == 'listo' &&
                            (p['codigo_qr']?.toString().isNotEmpty ??
                                false)) ...[
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _mostrarQr(p['codigo_qr'].toString()),
                            icon: const Icon(Icons.qr_code_2),
                            label: const Text('Mostrar QR de entrega'),
                          ),
                        ],
                      ]),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

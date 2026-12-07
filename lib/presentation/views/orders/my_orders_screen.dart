import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_input_formatter.dart';
import 'ampliar_pedido_dialog.dart';

/// Pedidos del cliente. Las politicas RLS impiden leer cuentas ajenas.
/// No se muestra el UUID ni el rol en la interfaz.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<Map<String, dynamic>> _pedidos = const [];
  bool _cargando = true;
  bool _hayError = false;
  final Set<String> _cancelando = <String>{};
  RealtimeChannel? _canalRealtime;
  Timer? _debounceRecarga;
  String? _pedidoIdQrAbierto;
  BuildContext? _qrDialogContext;

  @override
  void initState() {
    super.initState();
    _refrescar(mostrarCargando: true);
    _suscribirRealtime();
  }

  @override
  void dispose() {
    _debounceRecarga?.cancel();
    final canal = _canalRealtime;
    if (canal != null) {
      Supabase.instance.client.removeChannel(canal);
    }
    super.dispose();
  }

  void _suscribirRealtime() {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    final canal = Supabase.instance.client
        .channel(
            'pedidos_cliente_${uid}_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pedidos',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'cliente_id',
            value: uid,
          ),
          callback: (payload) {
            if (!mounted) return;
            final nuevo = payload.newRecord;
            final idActualizado = nuevo['id']?.toString();
            final estadoNuevo = nuevo['estado']?.toString();
            if (_pedidoIdQrAbierto != null &&
                idActualizado == _pedidoIdQrAbierto &&
                (estadoNuevo == 'entregado' ||
                    estadoNuevo == 'completado' ||
                    estadoNuevo == 'cancelado')) {
              _cerrarQrSiAbierto(estadoNuevo ?? '');
            }
            _programarRecargaSilenciosa();
          },
        );
    canal.subscribe();
    _canalRealtime = canal;
  }

  void _programarRecargaSilenciosa() {
    _debounceRecarga?.cancel();
    _debounceRecarga = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        _refrescar(mostrarCargando: false);
      }
    });
  }

  void _cerrarQrSiAbierto(String estadoNuevo) {
    final ctx = _qrDialogContext;
    if (ctx != null && ctx.mounted) {
      _qrDialogContext = null;
      _pedidoIdQrAbierto = null;
      Navigator.of(ctx).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              estadoNuevo == 'cancelado'
                  ? 'Tu pedido fue cancelado.'
                  : '¡Tu pedido ha sido entregado!',
            ),
            backgroundColor: estadoNuevo == 'cancelado'
                ? AppColors.error
                : AppColors.success,
          ),
        );
      }
    }
  }

  Future<List<Map<String, dynamic>>> _consultar() async {
    if (Supabase.instance.client.auth.currentUser == null) return [];
    final client = Supabase.instance.client;
    final filas = await client
        .from('pedidos')
        .select(
            'id, tipo_entrega, salon, estado, metodo_pago, pago_con, motivo_cancelacion, total, aviso_salon_at, created_at, '
            'pedido_detalles(nombre_producto, cantidad, precio_unitario, subtotal, agotado)')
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

  int _contarAgotadosEnPedidos(List<Map<String, dynamic>> lista) {
    var total = 0;
    for (final p in lista) {
      final detalles = p['pedido_detalles'];
      if (detalles is List) {
        for (final d in detalles) {
          if (d is Map && d['agotado'] == true) {
            total++;
          }
        }
      }
    }
    return total;
  }

  Future<void> _refrescar({bool mostrarCargando = false}) async {
    if (mostrarCargando && mounted) {
      setState(() {
        _cargando = true;
        _hayError = false;
      });
    }
    final agotadosAntes = _contarAgotadosEnPedidos(_pedidos);
    final yaTeniaDatos = _pedidos.isNotEmpty;
    try {
      final datos = await _consultar();
      if (!mounted) return;
      final agotadosDespues = _contarAgotadosEnPedidos(datos);
      setState(() {
        _pedidos = datos;
        _cargando = false;
        _hayError = false;
      });
      if (yaTeniaDatos && agotadosDespues > agotadosAntes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Actualización: un producto de tu pedido se marcó como agotado y se ajustó el total.',
            ),
            backgroundColor: AppColors.warning,
          ),
        );
      } else if (yaTeniaDatos && agotadosDespues < agotadosAntes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Actualización: un producto de tu pedido vuelve a estar disponible y se actualizó el total.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
      if (_pedidoIdQrAbierto != null) {
        for (final p in datos) {
          if (p['id']?.toString() == _pedidoIdQrAbierto) {
            final est = p['estado']?.toString() ?? '';
            if (est == 'entregado' ||
                est == 'completado' ||
                est == 'cancelado') {
              _cerrarQrSiAbierto(est);
            }
            break;
          }
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _hayError = _pedidos.isEmpty;
      });
    }
  }

  Future<void> _mostrarQr(String pedidoId, String codigo) async {
    _pedidoIdQrAbierto = pedidoId;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        _qrDialogContext = ctx;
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
    _qrDialogContext = null;
    _pedidoIdQrAbierto = null;
  }

  Future<void> _confirmarCancelacion(String pedidoId) async {
    if (_cancelando.contains(pedidoId)) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar pedido'),
        content: const Text(
          '¿Seguro que deseas cancelar este pedido? Solo es posible cancelarlo mientras siga pendiente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() {
      _cancelando.add(pedidoId);
    });
    try {
      await Supabase.instance.client.rpc(
        'cliente_cancelar_pedido',
        params: {'p_pedido_id': pedidoId},
      );
      await _refrescar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pedido cancelado correctamente.'),
          backgroundColor: AppColors.success,
        ),
      );
    } on PostgrestException catch (e) {
      await _refrescar();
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
          content: Text('No se pudo cancelar el pedido. Intenta de nuevo.'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _cancelando.remove(pedidoId);
        });
      }
    }
  }

  String _nombreEstado(String value) {
    switch (value) {
      case 'pendiente':
        return 'Pendiente';
      case 'preparando':
        return 'Preparando';
      case 'listo':
        return 'Listo para entrega';
      case 'entregado':
      case 'completado':
        return 'Entregado';
      case 'cancelado':
        return 'Cancelado';
      default:
        return 'En seguimiento';
    }
  }

  Color _colorEstado(BuildContext context, String estado) {
    switch (estado) {
      case 'entregado':
      case 'completado':
        return AppColors.successOf(context);
      case 'cancelado':
        return AppColors.errorOf(context);
      case 'listo':
        return AppColors.primaryOf(context);
      case 'preparando':
        return AppColors.infoOf(context);
      default:
        return AppColors.warningOf(context);
    }
  }

  int _indiceProgreso(String estado) {
    switch (estado) {
      case 'pendiente':
        return 0;
      case 'preparando':
        return 1;
      case 'listo':
        return 2;
      case 'entregado':
      case 'completado':
        return 3;
      default:
        return -1;
    }
  }

  Widget _barraProgresoEstado(BuildContext context, String estado) {
    final pasoActual = _indiceProgreso(estado);
    if (pasoActual < 0) return const SizedBox.shrink();
    const pasos = ['Pendiente', 'Preparando', 'Listo', 'Entregado'];
    final colorActivo = _colorEstado(context, estado);
    final divider = AppColors.dividerOf(context);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          for (var i = 0; i < pasos.length; i++)
            Expanded(
              child: Column(
                children: [
                  Container(
                    height: 5,
                    margin:
                        EdgeInsets.only(right: i < pasos.length - 1 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: i <= pasoActual ? colorActivo : divider,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pasos[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight:
                          i == pasoActual ? FontWeight.bold : FontWeight.w500,
                      color: i <= pasoActual
                          ? AppColors.textPrimaryOf(context)
                          : AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_hayError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_outlined,
                  size: 54, color: AppColors.primaryOf(context)),
              const SizedBox(height: 12),
              const Text('No pudimos consultar tus pedidos.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _refrescar(mostrarCargando: true),
                child: const Text('Volver a intentar'),
              ),
            ],
          ),
        ),
      );
    }
    final pedidos = _pedidos;
    if (pedidos.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _refrescar(mostrarCargando: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 140),
            Icon(Icons.receipt_long_outlined,
                size: 66, color: AppColors.primaryOf(context)),
            const SizedBox(height: 14),
            const Center(
                child: Text('Todavía no tienes pedidos',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
            const SizedBox(height: 8),
            const Center(
                child: Text('Agrega algo al carrito y confirma tu pedido.')),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _refrescar(mostrarCargando: false),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: pedidos.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final p = pedidos[index];
          final estado = p['estado']?.toString() ?? '';
          final tipo = p['tipo_entrega']?.toString() ?? '';
          final fecha = DateTime.tryParse(p['created_at']?.toString() ?? '');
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
                    _barraProgresoEstado(context, estado),
                    Builder(
                      builder: (context) {
                        final hayAgotados = items.any(
                          (d) => d is Map && d['agotado'] == true,
                        );
                        if (!hayAgotados) return const SizedBox.shrink();
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warningOf(context)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.warningOf(context)
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 20,
                                color: AppColors.warningOf(context),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Uno o más productos de tu pedido se agotaron y ya fueron descontados del total.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimaryOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const Divider(height: 20),
                    for (final detalle in items)
                      Builder(
                        builder: (context) {
                          final agotado =
                              detalle is Map && detalle['agotado'] == true;
                          final cantidad =
                              (detalle is Map ? detalle['cantidad'] : 0) ?? 0;
                          final subtotalRaw =
                              detalle is Map ? detalle['subtotal'] : null;
                          final precioUnitRaw = detalle is Map
                              ? detalle['precio_unitario']
                              : null;
                          final subtotal = subtotalRaw is num
                              ? subtotalRaw.toDouble()
                              : double.tryParse(
                                      subtotalRaw?.toString() ?? '') ??
                                  ((precioUnitRaw is num
                                          ? precioUnitRaw.toDouble()
                                          : double.tryParse(
                                                  precioUnitRaw?.toString() ??
                                                      '') ??
                                              0.0) *
                                      (cantidad is num
                                          ? cantidad.toDouble()
                                          : double.tryParse(
                                                  cantidad.toString()) ??
                                              0.0));
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    '$cantidad × ${detalle['nombre_producto'] ?? 'Producto'}',
                                    style: TextStyle(
                                      decoration: agotado
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: agotado
                                          ? AppColors.textSecondaryOf(context)
                                          : AppColors.textPrimaryOf(context),
                                      fontWeight: agotado
                                          ? FontWeight.w500
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (agotado) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.errorOf(context)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Agotado',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.errorOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 8),
                                Text(
                                  '\$${FormatoMoneda.formatear(subtotal)}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    decoration: agotado
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: agotado
                                        ? AppColors.errorOf(context)
                                        : AppColors.textPrimaryOf(context),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 6),
                    Text('Total: \$${FormatoMoneda.formatear(total)} MXN',
                        style: TextStyle(
                            fontSize: 16,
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
                    if (estado == 'cancelado' &&
                        (p['motivo_cancelacion']?.toString().isNotEmpty ??
                            false)) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Motivo: ${p['motivo_cancelacion']}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.errorOf(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (estado == 'pendiente' &&
                        (p['id']?.toString().isNotEmpty ?? false)) ...[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () async {
                          final guardado = await showDialog<bool>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => AmpliarPedidoDialog(pedido: p),
                          );
                          if (!mounted || guardado != true) return;
                          await _refrescar();
                          if (!mounted) return;
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('Productos agregados a tu pedido.')),
                          );
                        },
                        icon: const Icon(Icons.add_shopping_cart),
                        label: const Text('Agregar productos'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _cancelando.contains(p['id'].toString())
                            ? null
                            : () => _confirmarCancelacion(p['id'].toString()),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.errorOf(context),
                          side: BorderSide(
                            color: AppColors.errorOf(context),
                          ),
                        ),
                        icon: _cancelando.contains(p['id'].toString())
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.cancel_outlined),
                        label: Text(
                          _cancelando.contains(p['id'].toString())
                              ? 'Cancelando...'
                              : 'Cancelar pedido',
                        ),
                      ),
                    ],
                    if (tipo == 'salon' &&
                        estado == 'listo' &&
                        p['aviso_salon_at'] != null) ...[
                      Builder(
                        builder: (context) {
                          final avisoDt = DateTime.tryParse(
                            p['aviso_salon_at']?.toString() ?? '',
                          )?.toLocal();
                          final horaAviso = avisoDt == null
                              ? ''
                              : ' (${DateFormat('HH:mm').format(avisoDt)})';
                          final salonTexto =
                              (p['salon']?.toString().trim().isNotEmpty ??
                                      false)
                                  ? ' del salón ${p['salon']}'
                                  : ' de tu salón';
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.successOf(context)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.successOf(context)
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.notifications_active_rounded,
                                  size: 22,
                                  color: AppColors.successOf(context),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '¡Ya estamos afuera$salonTexto!$horaAviso Sal con tu código QR para recoger tu pedido.',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimaryOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                    if (estado == 'listo' &&
                        (p['codigo_qr']?.toString().isNotEmpty ?? false)) ...[
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () => _mostrarQr(
                          p['id']?.toString() ?? '',
                          p['codigo_qr'].toString(),
                        ),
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
  }
}

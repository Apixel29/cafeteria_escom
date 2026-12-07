import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_input_formatter.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../widgets/notification_bell.dart';
import 'delivery_qr_scanner_screen.dart';

/// Operación de pedidos para personal autorizado (empleado y administrador).
/// Incluye resumen compacto en una sola línea, cola FIFO de 3 pendientes,
/// tarjetas resumidas y modal completo con acciones por pedido y producto.
class StaffHomeScreen extends ConsumerStatefulWidget {
  final bool esAdministrador;

  const StaffHomeScreen({
    super.key,
    this.esAdministrador = false,
  });

  @override
  ConsumerState<StaffHomeScreen> createState() => _StaffHomeScreenState();
}

class _StaffHomeScreenState extends ConsumerState<StaffHomeScreen> {
  List<Map<String, dynamic>> _pedidos = const [];
  bool _cargando = true;
  bool _hayError = false;
  String _filtro = 'todos';
  String _tipoEntrega = 'todos';
  final Set<String> _procesando = <String>{};
  RealtimeChannel? _canalRealtime;
  Timer? _debounceRecarga;

  @override
  void initState() {
    super.initState();
    _actualizarLista(mostrarCargando: true);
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
    if (Supabase.instance.client.auth.currentSession == null) return;
    final prefijo = widget.esAdministrador ? 'admin' : 'staff';
    final canal = Supabase.instance.client
        .channel('pedidos_${prefijo}_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pedidos',
          callback: (_) {
            if (!mounted) return;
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
        _actualizarLista(mostrarCargando: false);
      }
    });
  }

  Future<List<Map<String, dynamic>>> _cargarPedidos() async {
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) {
      throw StateError('No hay una sesión iniciada.');
    }
    final rows = await client
        .from('pedidos')
        .select('id, tipo_entrega, salon, estado, metodo_pago, pago_con, '
            'motivo_cancelacion, total, aviso_salon_at, created_at, '
            'pedido_detalles(producto_id, nombre_producto, cantidad, subtotal, agotado)')
        .order('created_at', ascending: false)
        .limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _actualizarLista({bool mostrarCargando = false}) async {
    if (mostrarCargando && mounted) {
      setState(() {
        _cargando = true;
        _hayError = false;
      });
    }
    try {
      final datos = await _cargarPedidos();
      if (!mounted) return;
      setState(() {
        _pedidos = datos;
        _cargando = false;
        _hayError = false;
      });
    } catch (e) {
      debugPrint('Error consultando pedidos: $e');
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _hayError = _pedidos.isEmpty;
      });
    }
  }

  Future<void> _abrirEscaner() async {
    final confirmado = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const DeliveryQrScannerScreen(),
      ),
    );
    if (!mounted) return;
    if (confirmado == true) {
      await _actualizarLista();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrega confirmada. Pedido entregado.'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _cerrarSesion() async {
    try {
      await ref.read(authViewModelProvider.notifier).logout();
      if (mounted) context.go('/login');
    } catch (e) {
      debugPrint('Error cerrando sesión: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cerrar sesión.')),
      );
    }
  }

  Future<bool> _cambiarEstado(
    String pedidoId,
    String accion, {
    String? motivo,
  }) async {
    if (_procesando.contains(pedidoId)) return false;
    setState(() {
      _procesando.add(pedidoId);
    });
    try {
      await Supabase.instance.client.rpc(
        'personal_actualizar_pedido',
        params: <String, dynamic>{
          'p_pedido_id': pedidoId,
          'p_accion': accion,
          'p_motivo': motivo,
        },
      );
      await _actualizarLista();
      if (!mounted) return true;
      final mensaje = switch (accion) {
        'pendiente' => 'Pedido devuelto a pendiente.',
        'preparando' => 'Pedido en preparación.',
        'listo' => 'Pedido marcado como listo.',
        'entregado' => 'Pedido marcado como entregado.',
        'cancelado' => 'Pedido cancelado y existencias restauradas.',
        _ => 'Estado del pedido actualizado.',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(mensaje),
          backgroundColor: AppColors.success,
        ),
      );
      return true;
    } on PostgrestException catch (e) {
      debugPrint('Supabase al modificar pedido: ${e.code}: ${e.message}');
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.error,
        ),
      );
      return false;
    } catch (e) {
      debugPrint('Error al modificar pedido: $e');
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo actualizar el pedido. Intenta de nuevo.'),
          backgroundColor: AppColors.error,
        ),
      );
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _procesando.remove(pedidoId);
        });
      }
    }
  }

  Future<Map<String, dynamic>?> _marcarProductoAgotado(
    String pedidoId,
    String productoId,
    String nombreProducto,
  ) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marcar producto como agotado'),
        content: Text(
          '¿Marcar "$nombreProducto" como agotado?\n\n'
          'Su stock pasará a 0, se ocultará del menú y se descontará del total de este pedido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Marcar agotado'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return null;

    try {
      final res = await Supabase.instance.client.rpc(
        'personal_marcar_producto_agotado',
        params: <String, dynamic>{
          'p_pedido_id': pedidoId,
          'p_producto_id': productoId,
        },
      );
      await _actualizarLista(mostrarCargando: false);
      if (!mounted) return null;
      final data =
          res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      final nuevoTotal = (data['nuevo_total'] as num?)?.toDouble();
      final activos = (data['productos_activos'] as num?)?.toInt();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            activos == 0
                ? '"$nombreProducto" marcado agotado. No quedan productos activos: cancela el pedido.'
                : '"$nombreProducto" descontado. Nuevo total: \$${FormatoMoneda.formatear(nuevoTotal ?? 0)} MXN.',
          ),
          backgroundColor: AppColors.warning,
        ),
      );
      return data;
    } on PostgrestException catch (e) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.error,
        ),
      );
      return null;
    } catch (_) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo marcar el producto como agotado.'),
          backgroundColor: AppColors.error,
        ),
      );
      return null;
    }
  }

  Future<Map<String, dynamic>?> _deshacerProductoAgotado(
    String pedidoId,
    String productoId,
    String nombreProducto,
  ) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Deshacer agotamiento'),
        content: Text(
          '¿Cancelar el agotamiento de "$nombreProducto"?\n\n'
          'Se restaurará su stock previo y volverá a incluirse en el total de este pedido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Deshacer'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return null;

    try {
      final res = await Supabase.instance.client.rpc(
        'personal_deshacer_producto_agotado',
        params: <String, dynamic>{
          'p_pedido_id': pedidoId,
          'p_producto_id': productoId,
        },
      );
      await _actualizarLista(mostrarCargando: false);
      if (!mounted) return null;
      final data =
          res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      final nuevoTotal = (data['nuevo_total'] as num?)?.toDouble();
      final stockRestaurado = (data['stock_restaurado'] as num?)?.toInt();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"$nombreProducto" restaurado (stock: ${stockRestaurado ?? 0}). '
            'Total: \$${FormatoMoneda.formatear(nuevoTotal ?? 0)} MXN.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      return data;
    } on PostgrestException catch (e) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.error,
        ),
      );
      return null;
    } catch (_) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo deshacer el agotamiento.'),
          backgroundColor: AppColors.error,
        ),
      );
      return null;
    }
  }

  Future<bool> _cancelar(String pedidoId) async {
    final motivo = await showDialog<String>(
      context: context,
      builder: (_) => const _MotivoCancelacionDialog(),
    );
    if (motivo == null || motivo.trim().length < 5 || !mounted) return false;
    return _cambiarEstado(pedidoId, 'cancelado', motivo: motivo.trim());
  }

  Future<String?> _avisarLlegadaSalon(String pedidoId, String salon) async {
    if (_procesando.contains(pedidoId)) return null;
    setState(() {
      _procesando.add(pedidoId);
    });
    try {
      final res = await Supabase.instance.client.rpc(
        'personal_avisar_llegada_salon',
        params: <String, dynamic>{'p_pedido_id': pedidoId},
      );
      await _actualizarLista(mostrarCargando: false);
      if (!mounted) return res?.toString();
      final destino = salon.trim().isNotEmpty ? ' del salón ${salon.trim()}' : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Aviso enviado al cliente: ya estás afuera$destino.'),
          backgroundColor: AppColors.success,
        ),
      );
      return res?.toString() ?? DateTime.now().toUtc().toIso8601String();
    } on PostgrestException catch (e) {
      debugPrint('Supabase al avisar llegada al salón: ${e.code}: ${e.message}');
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.error,
        ),
      );
      return null;
    } catch (e) {
      debugPrint('Error al avisar llegada al salón: $e');
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo enviar el aviso al cliente. Intenta de nuevo.'),
          backgroundColor: AppColors.error,
        ),
      );
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _procesando.remove(pedidoId);
        });
      }
    }
  }

  String _folio(Map<String, dynamic> p) {
    final id = p['id']?.toString() ?? '';
    return id.isEmpty ? 'SIN REF.' : id.split('-').first.toUpperCase();
  }

  String _hora(dynamic valor) {
    final dt = DateTime.tryParse(valor?.toString() ?? '');
    if (dt == null) return '--:--';
    return DateFormat('HH:mm').format(dt.toLocal());
  }

  String _fechaCompleta(dynamic valor) {
    final dt = DateTime.tryParse(valor?.toString() ?? '');
    if (dt == null) return 'Sin fecha';
    return DateFormat('dd/MM/yyyy · HH:mm').format(dt.toLocal());
  }

  Color _colorEstado(BuildContext context, String estado) {
    switch (estado) {
      case 'pendiente':
        return AppColors.warningOf(context);
      case 'preparando':
        return AppColors.infoOf(context);
      case 'listo':
        return AppColors.primaryOf(context);
      case 'entregado':
      case 'completado':
        return AppColors.successOf(context);
      case 'cancelado':
        return AppColors.errorOf(context);
      default:
        return AppColors.textSecondaryOf(context);
    }
  }

  String _etiquetaEstado(String estado) {
    switch (estado) {
      case 'pendiente':
        return 'Pendiente';
      case 'preparando':
        return 'Preparando';
      case 'listo':
        return 'Listo';
      case 'entregado':
      case 'completado':
        return 'Entregado';
      case 'cancelado':
        return 'Cancelado';
      default:
        return 'Sin estado';
    }
  }

  /// Resumen compacto en una sola línea: solo ícono intuitivo + cantidad.
  Widget _resumenCompacto(List<Map<String, dynamic>> pedidos) {
    final estados = <(String, String, IconData, Color)>[
      (
        'pendiente',
        'Pendientes',
        Icons.schedule_rounded,
        AppColors.warningOf(context),
      ),
      (
        'preparando',
        'Preparando',
        Icons.soup_kitchen_outlined,
        AppColors.infoOf(context),
      ),
      (
        'listo',
        'Listos',
        Icons.inventory_2_outlined,
        AppColors.primaryOf(context),
      ),
      (
        'entregado',
        'Entregados',
        Icons.check_circle_outline,
        AppColors.successOf(context),
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < estados.length; i++) ...[
          Expanded(
            child: Tooltip(
              message: estados[i].$2,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() {
                    _filtro =
                        _filtro == estados[i].$1 ? 'todos' : estados[i].$1;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _filtro == estados[i].$1
                        ? estados[i].$4.withValues(alpha: 0.16)
                        : AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _filtro == estados[i].$1
                          ? estados[i].$4
                          : AppColors.dividerOf(context),
                      width: _filtro == estados[i].$1 ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(estados[i].$3, color: estados[i].$4, size: 20),
                      const SizedBox(width: 6),
                      Text(
                        '${pedidos.where((p) => p['estado'] == estados[i].$1).length}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: estados[i].$4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (i < estados.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }

  /// Devuelve los 3 pedidos pendientes más antiguos ordenados en cola FIFO.
  List<Map<String, dynamic>> _colaFifoPendientes(
    List<Map<String, dynamic>> pedidos,
  ) {
    final pendientes =
        pedidos.where((p) => p['estado']?.toString() == 'pendiente').toList();
    pendientes.sort((a, b) {
      final fa = DateTime.tryParse(a['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final fb = DateTime.tryParse(b['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return fa.compareTo(fb);
    });
    return pendientes.take(3).toList();
  }

  /// Tarjeta compacta: N° de pedido, hora, al menos un producto y tipo (pickup/salón).
  Widget _tarjetaResumida(
    Map<String, dynamic> p, {
    int? posicionFifo,
  }) {
    final folio = _folio(p);
    final estado = p['estado']?.toString() ?? '';
    final colorEstado = _colorEstado(context, estado);
    final esSalon = p['tipo_entrega'] == 'salon';
    final salon = p['salon']?.toString().trim() ?? '';
    final detalles = p['pedido_detalles'] is List
        ? List<dynamic>.from(p['pedido_detalles'] as List)
        : <dynamic>[];

    String resumenProducto = 'Sin productos';
    if (detalles.isNotEmpty && detalles.first is Map) {
      final primero = detalles.first as Map;
      final cant = primero['cantidad'] ?? 1;
      final nombre = primero['nombre_producto']?.toString() ?? 'Producto';
      final extras = detalles.length - 1;
      resumenProducto =
          extras > 0 ? '$cant × $nombre (+$extras más)' : '$cant × $nombre';
    }

    final etiquetaTipo =
        esSalon ? (salon.isNotEmpty ? 'Salón $salon' : 'Salón') : 'Pickup';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: posicionFifo != null
              ? AppColors.warningOf(context).withValues(alpha: 0.55)
              : AppColors.dividerOf(context),
          width: posicionFifo != null ? 1.3 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => _abrirDetallePedido(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (posicionFifo != null) ...[
                CircleAvatar(
                  radius: 15,
                  backgroundColor:
                      AppColors.warningOf(context).withValues(alpha: 0.16),
                  child: Text(
                    '$posicionFifo',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.warningOf(context),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '#$folio',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryOf(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.access_time,
                          size: 14,
                          color: AppColors.textSecondaryOf(context),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          _hora(p['created_at']),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorEstado.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _etiquetaEstado(estado),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: colorEstado,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      resumenProducto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariantOf(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                esSalon
                                    ? Icons.meeting_room_outlined
                                    : Icons.storefront_outlined,
                                size: 14,
                                color: AppColors.primaryOf(context),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                etiquetaTipo,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (esSalon &&
                            estado == 'listo' &&
                            p['aviso_salon_at'] != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.successOf(context)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.notifications_active_outlined,
                                  size: 13,
                                  color: AppColors.successOf(context),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Afuera · ${_hora(p['aviso_salon_at'])}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.successOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const Spacer(),
                        Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Modal completo al tocar un pedido: info detallada, productos con botón
  /// "Agotado" (recalculando total), bloqueo de salida si no quedan productos
  /// activos hasta cancelar el pedido, selector de estado y botón de cancelar.
  Future<void> _abrirDetallePedido(Map<String, dynamic> pedidoInicial) async {
    final id = pedidoInicial['id']?.toString() ?? '';
    if (id.isEmpty) return;

    String estadoActual = pedidoInicial['estado']?.toString() ?? 'pendiente';
    double totalActual = (pedidoInicial['total'] as num?)?.toDouble() ?? 0;
    String? avisoSalonActual = pedidoInicial['aviso_salon_at']?.toString();
    bool ocupadoModal = false;
    bool intentoSalirBloqueado = false;

    final List<Map<String, dynamic>> detalles =
        pedidoInicial['pedido_detalles'] is List
            ? (pedidoInicial['pedido_detalles'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList()
            : <Map<String, dynamic>>[];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      showDragHandle: false,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final folio = _folio(pedidoInicial);
            final esSalon = pedidoInicial['tipo_entrega'] == 'salon';
            final salon = pedidoInicial['salon']?.toString() ?? '';
            final metodo =
                pedidoInicial['metodo_pago']?.toString() ?? 'efectivo';
            final pagoConVal = pedidoInicial['pago_con'];
            final pagoCon = pagoConVal is num
                ? pagoConVal.toDouble()
                : double.tryParse(pagoConVal?.toString() ?? '');
            final colorEstado = _colorEstado(modalContext, estadoActual);

            final productosActivos =
                detalles.where((d) => d['agotado'] != true).length;
            final sinProductosActivos =
                detalles.isNotEmpty && productosActivos == 0;
            final debeCancelarParaSalir = sinProductosActivos &&
                estadoActual != 'cancelado' &&
                estadoActual != 'entregado';

            final iconoPago = switch (metodo) {
              'tarjeta' => Icons.credit_card_outlined,
              'transferencia' => Icons.account_balance_outlined,
              _ => Icons.payments_outlined,
            };
            final textoPago = switch (metodo) {
              'transferencia' =>
                'Transferencia · Verificar comprobante del cliente',
              'tarjeta' => esSalon
                  ? 'Tarjeta · Llevar terminal al salón'
                  : 'Tarjeta en caja',
              _ => (esSalon && pagoCon != null)
                  ? 'Efectivo · Paga con \$${FormatoMoneda.formatear(pagoCon)} · Cambio: \$${FormatoMoneda.formatear((pagoCon - totalActual).clamp(0, double.infinity))}'
                  : 'Efectivo',
            };

            final puedeEditarEstado = !debeCancelarParaSalir &&
                estadoActual != 'cancelado' &&
                estadoActual != 'entregado';
            final puedeCancelar = estadoActual == 'pendiente' ||
                estadoActual == 'preparando' ||
                estadoActual == 'listo';

            return PopScope(
              canPop: !debeCancelarParaSalir,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && debeCancelarParaSalir) {
                  setModalState(() {
                    intentoSalirBloqueado = true;
                  });
                }
              },
              child: SafeArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(modalContext).height * 0.88,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Encabezado con botón de cierre controlado
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Pedido #$folio',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryOf(modalContext),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colorEstado.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Text(
                                _etiquetaEstado(estadoActual),
                                style: TextStyle(
                                  color: colorEstado,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: debeCancelarParaSalir
                                  ? 'Cancela el pedido antes de salir'
                                  : 'Cerrar',
                              onPressed: () {
                                if (debeCancelarParaSalir) {
                                  setModalState(() {
                                    intentoSalirBloqueado = true;
                                  });
                                  return;
                                }
                                Navigator.of(modalContext).pop();
                              },
                              icon: Icon(
                                Icons.close,
                                color: debeCancelarParaSalir
                                    ? AppColors.textSecondaryOf(modalContext)
                                        .withValues(alpha: 0.4)
                                    : AppColors.textPrimaryOf(modalContext),
                              ),
                            ),
                          ],
                        ),

                        // Alerta bloqueante si todos los productos quedaron agotados
                        if (debeCancelarParaSalir) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.errorOf(modalContext)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.errorOf(modalContext),
                                width: intentoSalirBloqueado ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: AppColors.errorOf(modalContext),
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'No quedan productos disponibles en este pedido. Cancela el pedido o deshaz el agotamiento para continuar.',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.errorOf(modalContext),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 6),
                        Text(
                          _fechaCompleta(pedidoInicial['created_at']),
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondaryOf(modalContext),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              esSalon
                                  ? Icons.meeting_room_outlined
                                  : Icons.storefront_outlined,
                              size: 18,
                              color: AppColors.primaryOf(modalContext),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              esSalon
                                  ? 'Entrega al salón${salon.isNotEmpty ? ': $salon' : ''}'
                                  : 'Recoger en cafetería (Pickup)',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),

                        // Método de pago destacado (con cambio recalculado en vivo)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariantOf(modalContext),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.dividerOf(modalContext),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                iconoPago,
                                size: 20,
                                color: AppColors.primaryOf(modalContext),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  textoPago,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        AppColors.textPrimaryOf(modalContext),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const Divider(height: 24),

                        // Productos del pedido con opción "Marcar agotado" por producto
                        const Text(
                          'Productos del pedido',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final item in detalles)
                          Builder(
                            builder: (_) {
                              final prodId =
                                  item['producto_id']?.toString() ?? '';
                              final prodNombre =
                                  item['nombre_producto']?.toString() ??
                                      'Producto';
                              final cantidad = item['cantidad'] ?? 0;
                              final subtotalItem =
                                  (item['subtotal'] as num?)?.toDouble() ?? 0;
                              final yaAgotado = item['agotado'] == true;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: yaAgotado
                                      ? AppColors.errorOf(modalContext)
                                          .withValues(alpha: 0.08)
                                      : AppColors.surfaceVariantOf(modalContext)
                                          .withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(12),
                                  border: yaAgotado
                                      ? Border.all(
                                          color: AppColors.errorOf(modalContext)
                                              .withValues(alpha: 0.35),
                                        )
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '$cantidad × $prodNombre',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              decoration: yaAgotado
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                              color: yaAgotado
                                                  ? AppColors.textSecondaryOf(
                                                      modalContext)
                                                  : AppColors.textPrimaryOf(
                                                      modalContext),
                                            ),
                                          ),
                                          if (subtotalItem > 0)
                                            Text(
                                              yaAgotado
                                                  ? 'Descontado (-\$${FormatoMoneda.formatear(subtotalItem)})'
                                                  : '\$${FormatoMoneda.formatear(subtotalItem)} MXN',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: yaAgotado
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                                color: yaAgotado
                                                    ? AppColors.errorOf(
                                                        modalContext)
                                                    : AppColors.textSecondaryOf(
                                                        modalContext),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (prodId.isNotEmpty &&
                                        estadoActual != 'cancelado' &&
                                        estadoActual != 'entregado')
                                      TextButton.icon(
                                        onPressed: ocupadoModal
                                            ? null
                                            : () async {
                                                setModalState(() {
                                                  ocupadoModal = true;
                                                });
                                                final res = yaAgotado
                                                    ? await _deshacerProductoAgotado(
                                                        id,
                                                        prodId,
                                                        prodNombre,
                                                      )
                                                    : await _marcarProductoAgotado(
                                                        id,
                                                        prodId,
                                                        prodNombre,
                                                      );
                                                if (!modalContext.mounted) {
                                                  return;
                                                }
                                                setModalState(() {
                                                  ocupadoModal = false;
                                                  if (res != null) {
                                                    item['agotado'] =
                                                        !yaAgotado;
                                                    if (yaAgotado) {
                                                      intentoSalirBloqueado =
                                                          false;
                                                    }
                                                    final nuevoTotal =
                                                        (res['nuevo_total']
                                                                as num?)
                                                            ?.toDouble();
                                                    if (nuevoTotal != null) {
                                                      totalActual = nuevoTotal;
                                                    } else {
                                                      totalActual = yaAgotado
                                                          ? totalActual +
                                                              subtotalItem
                                                          : (totalActual -
                                                                  subtotalItem)
                                                              .clamp(
                                                              0,
                                                              double.infinity,
                                                            );
                                                    }
                                                  }
                                                });
                                              },
                                        style: TextButton.styleFrom(
                                          foregroundColor: yaAgotado
                                              ? AppColors.primaryOf(
                                                  modalContext)
                                              : AppColors.errorOf(modalContext),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        icon: Icon(
                                          yaAgotado
                                              ? Icons.undo_rounded
                                              : Icons
                                                  .remove_shopping_cart_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          yaAgotado
                                              ? 'Deshacer'
                                              : 'Marcar agotado',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),

                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'Total actualizado: \$${FormatoMoneda.formatear(totalActual)} MXN',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryOf(modalContext),
                            ),
                          ),
                        ),

                        if (estadoActual == 'cancelado' &&
                            (pedidoInicial['motivo_cancelacion']
                                    ?.toString()
                                    .isNotEmpty ??
                                false)) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Motivo de cancelación: ${pedidoInicial['motivo_cancelacion']}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.errorOf(modalContext),
                            ),
                          ),
                        ],

                        // Selector de estado del pedido
                        if (puedeEditarEstado) ...[
                          const Divider(height: 24),
                          const Text(
                            'Cambiar estado del pedido',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final est
                                  in const <(String, String, IconData)>[
                                (
                                  'pendiente',
                                  'Pendiente',
                                  Icons.schedule_rounded
                                ),
                                (
                                  'preparando',
                                  'Preparando',
                                  Icons.soup_kitchen_outlined
                                ),
                                ('listo', 'Listo', Icons.inventory_2_outlined),
                                (
                                  'entregado',
                                  'Entregado',
                                  Icons.check_circle_outline
                                ),
                              ])
                                ChoiceChip(
                                  avatar: Icon(
                                    est.$3,
                                    size: 16,
                                    color: estadoActual == est.$1
                                        ? Colors.white
                                        : _colorEstado(modalContext, est.$1),
                                  ),
                                  label: Text(est.$2),
                                  selected: estadoActual == est.$1,
                                  selectedColor: AppColors.isDark(modalContext)
                                      ? AppColors.primaryContainerDark
                                      : AppColors.primary,
                                  backgroundColor:
                                      AppColors.surfaceVariantOf(modalContext),
                                  checkmarkColor: Colors.white,
                                  labelStyle: TextStyle(
                                    color: estadoActual == est.$1
                                        ? Colors.white
                                        : AppColors.textPrimaryOf(modalContext),
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onSelected: ocupadoModal ||
                                          estadoActual == est.$1
                                      ? null
                                      : (_) async {
                                          setModalState(() {
                                            ocupadoModal = true;
                                          });
                                          final ok =
                                              await _cambiarEstado(id, est.$1);
                                          if (!modalContext.mounted) return;
                                          setModalState(() {
                                            ocupadoModal = false;
                                            if (ok) estadoActual = est.$1;
                                          });
                                        },
                                ),
                            ],
                          ),
                        ],

                        // Aviso directo para entregas al salón cuando el pedido ya está listo
                        if (esSalon &&
                            estadoActual == 'listo' &&
                            !debeCancelarParaSalir) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: ocupadoModal
                                  ? null
                                  : () async {
                                      setModalState(() {
                                        ocupadoModal = true;
                                      });
                                      final nuevoAviso =
                                          await _avisarLlegadaSalon(id, salon);
                                      if (!modalContext.mounted) return;
                                      setModalState(() {
                                        ocupadoModal = false;
                                        if (nuevoAviso != null) {
                                          avisoSalonActual = nuevoAviso;
                                        }
                                      });
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.success,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 48),
                              ),
                              icon: const Icon(
                                Icons.notifications_active_outlined,
                              ),
                              label: Text(
                                avisoSalonActual == null
                                    ? 'Avisar: ya estoy afuera del salón'
                                    : 'Volver a avisar: estoy afuera del salón',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          if (avisoSalonActual != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 15,
                                  color: AppColors.successOf(modalContext),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Último aviso enviado a las ${_hora(avisoSalonActual)}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.successOf(modalContext),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],

                        // Botón de cancelar pedido (resaltado en rojo si es obligatorio cancelar)
                        if (puedeCancelar) ...[
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: debeCancelarParaSalir
                                ? FilledButton.icon(
                                    onPressed: ocupadoModal
                                        ? null
                                        : () async {
                                            setModalState(() {
                                              ocupadoModal = true;
                                            });
                                            final ok = await _cancelar(id);
                                            if (!modalContext.mounted) return;
                                            setModalState(() {
                                              ocupadoModal = false;
                                              if (ok) {
                                                estadoActual = 'cancelado';
                                              }
                                            });
                                            if (ok) {
                                              Navigator.of(modalContext).pop();
                                            }
                                          },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.error,
                                      foregroundColor: Colors.white,
                                      minimumSize:
                                          const Size(double.infinity, 50),
                                    ),
                                    icon: const Icon(Icons.cancel_outlined),
                                    label: const Text(
                                      'Cancelar pedido (obligatorio)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  )
                                : OutlinedButton.icon(
                                    onPressed: ocupadoModal
                                        ? null
                                        : () async {
                                            setModalState(() {
                                              ocupadoModal = true;
                                            });
                                            final ok = await _cancelar(id);
                                            if (!modalContext.mounted) return;
                                            setModalState(() {
                                              ocupadoModal = false;
                                              if (ok) {
                                                estadoActual = 'cancelado';
                                              }
                                            });
                                            if (ok) {
                                              Navigator.of(modalContext).pop();
                                            }
                                          },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          AppColors.errorOf(modalContext),
                                      side: BorderSide(
                                        color: AppColors.errorOf(modalContext),
                                      ),
                                    ),
                                    icon: const Icon(Icons.cancel_outlined),
                                    label: const Text('Cancelar pedido'),
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.esAdministrador ? 'Gestión de pedidos' : 'Panel del empleado',
        ),
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: 'Mi perfil',
            onPressed: () => context.push('/profile'),
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            tooltip: 'Actualizar pedidos',
            onPressed: _actualizarLista,
            icon: const Icon(Icons.refresh),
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
        backgroundColor: AppColors.isDark(context)
            ? AppColors.primaryContainerDark
            : AppColors.primary,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: const Icon(Icons.qr_code_scanner),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _hayError
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_outline,
                            size: 54, color: AppColors.primaryOf(context)),
                        const SizedBox(height: 12),
                        const Text('No pudimos consultar los pedidos.',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () =>
                              _actualizarLista(mostrarCargando: true),
                          child: const Text('Volver a intentar'),
                        ),
                      ],
                    ),
                  ),
                )
              : Builder(
                  builder: (context) {
                    final pedidos = _pedidos;
                    final totalPendientes =
                        pedidos.where((p) => p['estado'] == 'pendiente').length;
                    final colaFifo = _colaFifoPendientes(pedidos);

                    final visibles = pedidos.where((p) {
                      final coincideEstado =
                          _filtro == 'todos' || p['estado'] == _filtro;
                      final coincideEntrega = _tipoEntrega == 'todos' ||
                          p['tipo_entrega'] == _tipoEntrega;
                      return coincideEstado && coincideEntrega;
                    }).toList();

                    return RefreshIndicator(
                      onRefresh: () => _actualizarLista(mostrarCargando: false),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                        children: [
                          // 1. Resumen compacto en una sola línea (solo ícono + cantidad)
                          _resumenCompacto(pedidos),
                          const SizedBox(height: 18),

                          // 2. Primer bloque del dashboard: Cola FIFO de 3 pedidos pendientes
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Próximos pendientes (FIFO)',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.warningOf(context)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  totalPendientes == 0
                                      ? 'Sin pendientes'
                                      : '${colaFifo.length} de $totalPendientes',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.warningOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (colaFifo.isEmpty)
                            Card(
                              elevation: 0,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 18,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle_outline,
                                      color: AppColors.successOf(context),
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'No hay pedidos pendientes en fila.',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            for (var i = 0; i < colaFifo.length; i++)
                              _tarjetaResumida(
                                colaFifo[i],
                                posicionFifo: i + 1,
                              ),

                          // 3. Listado general con filtros
                          const SizedBox(height: 16),
                          const Text(
                            'Todos los pedidos',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final item in const <(String, String)>[
                                  ('todos', 'Todos'),
                                  ('pendiente', 'Pendientes'),
                                  ('preparando', 'Preparando'),
                                  ('listo', 'Listos'),
                                  ('entregado', 'Entregados'),
                                  ('cancelado', 'Cancelados'),
                                ])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(item.$2),
                                      selected: _filtro == item.$1,
                                      selectedColor: AppColors.isDark(context)
                                          ? AppColors.primaryContainerDark
                                          : AppColors.primary,
                                      backgroundColor:
                                          AppColors.surfaceVariantOf(context),
                                      checkmarkColor: Colors.white,
                                      labelStyle: TextStyle(
                                        color: _filtro == item.$1
                                            ? Colors.white
                                            : AppColors.textPrimaryOf(context),
                                        fontWeight: FontWeight.w600,
                                      ),
                                      onSelected: (_) => setState(() {
                                        _filtro = item.$1;
                                      }),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final item in const <(String, String)>[
                                ('todos', 'Todos'),
                                ('pickup', 'Pickup'),
                                ('salon', 'Entrega al salón'),
                              ])
                                ChoiceChip(
                                  label: Text(item.$2),
                                  selected: _tipoEntrega == item.$1,
                                  selectedColor: AppColors.isDark(context)
                                      ? AppColors.primaryContainerDark
                                      : AppColors.primary,
                                  backgroundColor:
                                      AppColors.surfaceVariantOf(context),
                                  checkmarkColor: Colors.white,
                                  labelStyle: TextStyle(
                                    color: _tipoEntrega == item.$1
                                        ? Colors.white
                                        : AppColors.textPrimaryOf(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onSelected: (_) => setState(() {
                                    _tipoEntrega = item.$1;
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (visibles.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(
                                child: Text('No hay pedidos en esta sección.'),
                              ),
                            )
                          else
                            ...visibles.map(_tarjetaResumida),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

class _MotivoCancelacionDialog extends StatefulWidget {
  const _MotivoCancelacionDialog();

  @override
  State<_MotivoCancelacionDialog> createState() =>
      _MotivoCancelacionDialogState();
}

class _MotivoCancelacionDialogState extends State<_MotivoCancelacionDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cancelar pedido'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Explica el motivo de la cancelación. '
              'Se devolverán las existencias al inventario.'),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 300,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Motivo obligatorio',
              hintText: 'Ej. Producto agotado o equipo fuera de servicio',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Volver'),
        ),
        ElevatedButton(
          onPressed: _controller.text.trim().length < 5
              ? null
              : () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Confirmar cancelación'),
        ),
      ],
    );
  }
}

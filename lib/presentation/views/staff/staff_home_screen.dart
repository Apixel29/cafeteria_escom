import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_input_formatter.dart';
import '../../viewmodels/auth_viewmodel.dart';
import 'delivery_qr_scanner_screen.dart';

/// Operación de pedidos para personal autorizado.
/// No muestra roles ni UID. La autorización real se valida en Supabase.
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
        .select('id, tipo_entrega, salon, estado, metodo_pago, pago_con, motivo_cancelacion, '
            'total, created_at, pedido_detalles(nombre_producto, cantidad)')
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

  Future<void> _cambiarEstado(String pedidoId, String accion,
      {String? motivo}) async {
    if (_procesando.contains(pedidoId)) return;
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
      if (!mounted) return;
      final mensaje = switch (accion) {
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
    } on PostgrestException catch (e) {
      debugPrint('Supabase al modificar pedido: ${e.code}: ${e.message}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.error,
        ),
      );
    } catch (e) {
      debugPrint('Error al modificar pedido: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo actualizar el pedido. Intenta de nuevo.'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _procesando.remove(pedidoId);
        });
      }
    }
  }

  Future<void> _confirmarListo(String pedidoId) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Pedido listo?'),
        content: const Text(
            'Se marcará como listo para recoger o entregar al salón.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await _cambiarEstado(pedidoId, 'listo');
    }
  }

  Future<void> _cancelar(String pedidoId) async {
    final motivo = await showDialog<String>(
      context: context,
      builder: (_) => const _MotivoCancelacionDialog(),
    );
    if (motivo != null && mounted) {
      await _cambiarEstado(pedidoId, 'cancelado', motivo: motivo);
    }
  }

  String _fecha(dynamic raw) {
    final fecha = DateTime.tryParse(raw?.toString() ?? '');
    return fecha == null
        ? 'Fecha no disponible'
        : DateFormat('dd/MM/yyyy · HH:mm').format(fecha.toLocal());
  }

  Widget _resumenPedidos(List<Map<String, dynamic>> pedidos) {
    final estados = <(String, String, IconData, Color)>[
      (
        'pendiente',
        'Pendientes',
        Icons.schedule,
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

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      mainAxisExtent: 110,
      children: [
        for (final item in estados)
          Card(
            color: AppColors.surfaceOf(context),
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: _filtro == item.$1
                    ? item.$4
                    : AppColors.dividerOf(context),
                width: _filtro == item.$1 ? 2 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                setState(() {
                  _filtro = _filtro == item.$1 ? 'todos' : item.$1;
                });
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          item.$3,
                          color: item.$4,
                          size: 28,
                        ),
                        const Spacer(),
                        Text(
                          '${pedidos.where(
                                (p) => p['estado'] == item.$1,
                              ).length}',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: item.$4,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      item.$2,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _pedidoCard(Map<String, dynamic> p) {
    final id = p['id']?.toString() ?? '';
    final folio = id.isEmpty ? 'SIN REF.' : id.split('-').first.toUpperCase();
    final estado = p['estado']?.toString() ?? '';
    final salon = p['salon']?.toString();
    final esSalon = p['tipo_entrega'] == 'salon';
    final total = (p['total'] as num?)?.toDouble() ?? 0;
    final detalles = p['pedido_detalles'] is List
        ? List<dynamic>.from(p['pedido_detalles'] as List)
        : <dynamic>[];
    final ocupado = _procesando.contains(id);
    Color colorEstado;
    switch (estado) {
      case 'pendiente':
        colorEstado = AppColors.warningOf(context);
        break;
      case 'preparando':
        colorEstado = AppColors.infoOf(context);
        break;
      case 'listo':
        colorEstado = AppColors.primaryOf(context);
        break;
      case 'entregado':
      case 'completado':
        colorEstado = AppColors.successOf(context);
        break;
      case 'cancelado':
        colorEstado = AppColors.errorOf(context);
        break;
      default:
        colorEstado = AppColors.textSecondaryOf(context);
        break;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pedido #$folio',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryOf(context),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    esSalon ? 'Entrega al salón' : 'Recoger en cafetería',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: colorEstado.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    estado.isEmpty
                        ? 'Sin estado'
                        : '${estado[0].toUpperCase()}${estado.substring(1)}',
                    style: TextStyle(
                        color: colorEstado,
                        fontWeight: FontWeight.w700,
                        fontSize: 12),
                  ),
                ),
              ],
            ),
            if (esSalon && salon != null && salon.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Salón: $salon'),
            ],
            const SizedBox(height: 6),
            Text(_fecha(p['created_at']),
                style: TextStyle(
                    fontSize: 12, color: AppColors.textSecondaryOf(context))),
            const Divider(height: 20),
            for (final detalle in detalles)
              if (detalle is Map)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${detalle['cantidad'] ?? 0} × ${detalle['nombre_producto'] ?? 'Producto'}',
                  ),
                ),
            const SizedBox(height: 6),
            Text('Total: \$${FormatoMoneda.formatear(total)} MXN',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryOf(context))),
            Builder(
              builder: (context) {
                final metodo = p['metodo_pago']?.toString() ?? 'efectivo';
                final pagoConVal = p['pago_con'];
                final pagoCon = pagoConVal is num
                    ? pagoConVal.toDouble()
                    : double.tryParse(pagoConVal?.toString() ?? '');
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
                      ? 'Efectivo · Paga con \$${FormatoMoneda.formatear(pagoCon)} · Cambio: \$${FormatoMoneda.formatear((pagoCon - total).clamp(0, double.infinity))}'
                      : 'Efectivo',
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
                          textoPago,
                          style: TextStyle(
                            fontSize: 14,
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
            if (estado == 'cancelado' &&
                (p['motivo_cancelacion']?.toString().isNotEmpty ?? false)) ...[
              const SizedBox(height: 10),
              Text('Motivo: ${p['motivo_cancelacion']}',
                  style: TextStyle(color: AppColors.textSecondaryOf(context))),
            ],
            if (estado == 'pendiente' ||
                estado == 'preparando' ||
                estado == 'listo') ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (estado == 'pendiente')
                    ElevatedButton.icon(
                      onPressed: ocupado
                          ? null
                          : () => _cambiarEstado(id, 'preparando'),
                      icon: const Icon(Icons.soup_kitchen_outlined),
                      label: const Text('Iniciar preparación'),
                    ),
                  if (estado == 'preparando')
                    ElevatedButton.icon(
                      onPressed: ocupado ? null : () => _confirmarListo(id),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Marcar listo'),
                    ),
                  OutlinedButton.icon(
                    onPressed: ocupado ? null : () => _cancelar(id),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Cancelar'),
                  ),
                ],
              ),
              if (estado == 'listo')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Entrega pendiente de confirmación con QR.',
                      style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondaryOf(context))),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos y entregas'),
        actions: [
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
                    final visibles = pedidos.where((p) {
                      final coincideEstado =
                          _filtro == 'todos' || p['estado'] == _filtro;

                      final coincideEntrega = _tipoEntrega == 'todos' ||
                          p['tipo_entrega'] == _tipoEntrega;

                      return coincideEstado && coincideEntrega;
                    }).toList();
                    return RefreshIndicator(
                      onRefresh: () =>
                          _actualizarLista(mostrarCargando: false),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.local_cafe_outlined,
                        color: Colors.white,
                        size: 34,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.esAdministrador
                            ? 'Gestión de pedidos'
                            : 'Panel del empleado',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Gestión de pedidos y entregas',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${pedidos.length} pedidos recientes',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Resumen de pedidos',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                _resumenPedidos(pedidos),
                const SizedBox(height: 20),
                const Text(
                  'Gestión de pedidos',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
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
                const SizedBox(height: 16),
                const Text(
                  'Tipo de entrega',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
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
                        backgroundColor: AppColors.surfaceVariantOf(context),
                        checkmarkColor: Colors.white,
                        labelStyle: TextStyle(
                          color: _tipoEntrega == item.$1
                              ? Colors.white
                              : AppColors.textPrimaryOf(context),
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) {
                          setState(() {
                            _tipoEntrega = item.$1;
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                  if (visibles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 65),
                      child:
                          Center(child: Text('No hay pedidos en esta sección.')),
                    ),
                  ...visibles.map(_pedidoCard),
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

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';

/// Agrega productos a un pedido existente; el servidor valida y calcula todo.
class AmpliarPedidoDialog extends StatefulWidget {
  const AmpliarPedidoDialog({super.key, required this.pedido});

  final Map<String, dynamic> pedido;

  @override
  State<AmpliarPedidoDialog> createState() => _AmpliarPedidoDialogState();
}

class _AmpliarPedidoDialogState extends State<AmpliarPedidoDialog> {
  final _cantidades = <String, int>{};
  late final Future<List<Map<String, dynamic>>> _productos;
  late final TextEditingController _efectivo;
  bool _guardando = false;
  String? _error;

  bool get _requiereEfectivo =>
      widget.pedido['tipo_entrega'] == 'salon' &&
      widget.pedido['metodo_pago'] == 'efectivo';

  double get _totalOriginal =>
      (widget.pedido['total'] as num?)?.toDouble() ?? 0;

  @override
  void initState() {
    super.initState();
    _efectivo = TextEditingController(
      text: widget.pedido['pago_con']?.toString() ?? '',
    );
    _productos = _consultarProductos();
  }

  @override
  void dispose() {
    _efectivo.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _consultarProductos() async {
    final filas = await Supabase.instance.client
        .from('productos')
        .select(
            'id, nombre, precio, stock, dias_disponibles, categorias!inner(activa)')
        .eq('disponible', true)
        .eq('categorias.activa', true)
        .gt('stock', 0)
        .gt('precio', 0)
        .order('nombre');
    final dia = DateTime.now().weekday;
    return filas
        .where((p) {
          final dias = p['dias_disponibles'];
          return dias is List && dias.contains(dia);
        })
        .map((p) => Map<String, dynamic>.from(p))
        .toList();
  }

  String _moneda(num valor) => '\$${valor.toStringAsFixed(2)}';

  Future<void> _guardar(double totalEstimado) async {
    if (_guardando || _cantidades.isEmpty) return;
    final pago = double.tryParse(_efectivo.text.trim());
    if (_requiereEfectivo &&
        (pago == null || !pago.isFinite || pago < totalEstimado)) {
      setState(() => _error = 'Indica con cuánto pagarás el nuevo total.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc('cliente_ampliar_pedido', params: {
        'p_pedido_id': widget.pedido['id'],
        'p_items': _cantidades.entries
            .map((e) => {'id': e.key, 'cantidad': e.value})
            .toList(),
        if (_requiereEfectivo) 'p_pago_con': pago,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'No se pudo confirmar. Revisa tu pedido antes de reintentar.');
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _productos,
      builder: (context, snapshot) {
        final productos = snapshot.data ?? [];
        final extra = productos.fold<double>(
            0,
            (total, p) =>
                total +
                (p['precio'] as num).toDouble() *
                    (_cantidades[p['id'].toString()] ?? 0));
        final total = _totalOriginal + extra;
        return AlertDialog(
          title: const Text('¿Se te olvidó algo?'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                      'Agrega productos a tu pedido pendiente. Conservas tu turno y QR.'),
                  const SizedBox(height: 12),
                  if (snapshot.connectionState != ConnectionState.done)
                    const Center(child: CircularProgressIndicator())
                  else if (snapshot.hasError)
                    const Text(
                        'No se pudo consultar el menú. Cierra y vuelve a intentar.')
                  else if (productos.isEmpty)
                    const Text('No hay productos disponibles hoy.')
                  else
                    for (final p in productos) _fila(p),
                  const Divider(),
                  Text('Total actual: ${_moneda(_totalOriginal)}'),
                  Text('Adicionales: ${_moneda(extra)}'),
                  const SizedBox(height: 6),
                  Text('Nuevo total estimado: ${_moneda(total)}',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryOf(context))),
                  if (_requiereEfectivo) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _efectivo,
                      enabled: !_guardando,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                          labelText: '¿Con cuánto pagarás?', prefixText: '\$ '),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!,
                        style: TextStyle(color: AppColors.errorOf(context))),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed:
                    _guardando ? null : () => Navigator.of(context).pop(false),
                child: const Text('Cerrar')),
            FilledButton(
                onPressed: _guardando || _cantidades.isEmpty
                    ? null
                    : () => _guardar(total),
                child: Text(_guardando ? 'Guardando...' : 'Agregar al pedido')),
          ],
        );
      },
    );
  }

  Widget _fila(Map<String, dynamic> p) {
    final id = p['id'].toString();
    final cantidad = _cantidades[id] ?? 0;
    final stock = (p['stock'] as num).toInt();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(p['nombre'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(_moneda(p['precio'] as num)),
              ])),
          IconButton(
              tooltip: 'Quitar',
              onPressed: _guardando || cantidad == 0
                  ? null
                  : () {
                      setState(() {
                        if (cantidad == 1) {
                          _cantidades.remove(id);
                        } else {
                          _cantidades[id] = cantidad - 1;
                        }
                      });
                    },
              icon: const Icon(Icons.remove_circle_outline)),
          Text('$cantidad'),
          IconButton(
              tooltip: 'Agregar',
              onPressed: _guardando ||
                      cantidad >= stock ||
                      cantidad >= 20 ||
                      (cantidad == 0 && _cantidades.length >= 20)
                  ? null
                  : () {
                      setState(() => _cantidades[id] = cantidad + 1);
                    },
              icon: const Icon(Icons.add_circle_outline)),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';

/// Catalogo real de Supabase. Las escrituras estan protegidas por RLS.
/// No expone identificadores ni informacion de roles en pantalla.
class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  final _supabase = Supabase.instance.client;
  final _busqueda = TextEditingController();
  late Future<_DatosCatalogo> _datosFuture;

  @override
  void initState() {
    super.initState();
    _datosFuture = _cargarDatos();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<_DatosCatalogo> _cargarDatos() async {
    try {
      final categorias = await _supabase
          .from('categorias')
          .select('id, nombre, orden')
          .order('orden');
      final productos = await _supabase
          .from('productos')
          .select('id, nombre, descripcion, precio, stock, disponible, imagen_url, categoria_id')
          .order('nombre');
      return _DatosCatalogo(
        categorias: categorias.map((c) => Map<String, dynamic>.from(c)).toList(),
        productos: productos.map((p) => Map<String, dynamic>.from(p)).toList(),
      );
    } catch (error) {
      debugPrint('Error al cargar catalogo: $error');
      rethrow;
    }
  }

  void _recargar() {
    if (!mounted) return;
    setState(() {
      _datosFuture = _cargarDatos();
    });
  }

  void _mensaje(String texto, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: error ? AppColors.error : AppColors.success,
      ),
    );
  }

  Future<void> _abrirFormulario(
    _DatosCatalogo datos, {
    Map<String, dynamic>? actual,
  }) async {
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => _FormularioProducto(
        categorias: datos.categorias,
        producto: actual,
      ),
    );
    if (payload == null) return;

    try {
      if (actual == null) {
        await _supabase.from('productos').insert(payload);
      } else {
        await _supabase
            .from('productos')
            .update(payload)
            .eq('id', actual['id'] as String);
      }
      _mensaje(actual == null ? 'Producto agregado.' : 'Producto actualizado.');
      _recargar();
    } catch (error) {
      debugPrint('Error al guardar producto: $error');
      _mensaje('No se pudo guardar. Revisa los datos y permisos.', error: true);
    }
  }

  Future<void> _cambiarVisibilidad(Map<String, dynamic> producto) async {
    final disponible = producto['disponible'] == true;
    if (disponible) {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ocultar producto'),
          content: Text(
            '¿Quieres retirar "${producto['nombre']}" del menu disponible? '
            'No se eliminara el registro.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Ocultar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
    }
    try {
      await _supabase.from('productos').update({
        'disponible': !disponible,
      }).eq('id', producto['id'] as String);
      _mensaje(disponible ? 'Producto ocultado.' : 'Producto disponible nuevamente.');
      _recargar();
    } catch (error) {
      debugPrint('Error al cambiar disponibilidad: $error');
      _mensaje('No se pudo cambiar la disponibilidad.', error: true);
    }
  }

  String _nombreCategoria(_DatosCatalogo datos, String? categoriaId) {
    for (final categoria in datos.categorias) {
      if (categoria['id'] == categoriaId) {
        return (categoria['nombre'] ?? '').toString();
      }
    }
    return 'Sin categoria';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Productos e inventario'),
        actions: [
          IconButton(
            tooltip: 'Actualizar catalogo',
            onPressed: _recargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<_DatosCatalogo>(
        future: _datosFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 52, color: AppColors.primary),
                    const SizedBox(height: 14),
                    const Text('No pudimos consultar los productos.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _recargar,
                      child: const Text('Volver a intentar'),
                    ),
                  ],
                ),
              ),
            );
          }

          final datos = snapshot.data!;
          final texto = _busqueda.text.trim().toLowerCase();
          final productos = datos.productos.where((p) {
            final nombre = (p['nombre'] ?? '').toString().toLowerCase();
            final descripcion = (p['descripcion'] ?? '').toString().toLowerCase();
            return nombre.contains(texto) || descripcion.contains(texto);
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  controller: _busqueda,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Buscar productos',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${datos.productos.length} productos registrados',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
              Expanded(
                child: productos.isEmpty
                    ? Center(
                        child: Text(
                          datos.productos.isEmpty
                              ? 'Aun no hay productos. Agrega el primero.'
                              : 'No hay coincidencias.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                        itemCount: productos.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final p = productos[index];
                          final disponible = p['disponible'] == true;
                          final precio = double.tryParse('${p['precio']}') ?? 0;
                          final stock = (p['stock'] as num?)?.toInt() ?? 0;
                          final url = (p['imagen_url'] ?? '').toString();
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 60,
                                      height: 60,
                                      child: url.isEmpty
                                          ? const ColoredBox(
                                              color: AppColors.surfaceVariant,
                                              child: Icon(Icons.restaurant_menu,
                                                  color: AppColors.primary),
                                            )
                                          : Image.network(
                                              url,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(Icons.restaurant_menu),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('${p['nombre']}',
                                            style: const TextStyle(fontWeight: FontWeight.w700)),
                                        Text(_nombreCategoria(
                                          datos,
                                          p['categoria_id'] as String?,
                                        ), style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        )),
                                        const SizedBox(height: 4),
                                        Text('\$${precio.toStringAsFixed(2)} MXN · Stock: $stock',
                                            style: const TextStyle(fontSize: 12)),
                                        Text(
                                          disponible ? 'Disponible' : 'Oculto',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: disponible
                                                ? AppColors.success
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    tooltip: 'Acciones del producto',
                                    onSelected: (accion) {
                                      if (accion == 'editar') {
                                        _abrirFormulario(datos, actual: p);
                                      } else {
                                        _cambiarVisibilidad(p);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                        value: 'editar',
                                        child: Text('Editar producto y stock'),
                                      ),
                                      PopupMenuItem(
                                        value: 'visibilidad',
                                        child: Text(disponible
                                            ? 'Ocultar del menu'
                                            : 'Volver a mostrar'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FutureBuilder<_DatosCatalogo>(
        future: _datosFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: () => _abrirFormulario(snapshot.data!),
            icon: const Icon(Icons.add),
            label: const Text('Agregar producto'),
          );
        },
      ),
    );
  }
}

class _DatosCatalogo {
  final List<Map<String, dynamic>> categorias;
  final List<Map<String, dynamic>> productos;
  const _DatosCatalogo({required this.categorias, required this.productos});
}

class _FormularioProducto extends StatefulWidget {
  final List<Map<String, dynamic>> categorias;
  final Map<String, dynamic>? producto;

  const _FormularioProducto({required this.categorias, this.producto});

  @override
  State<_FormularioProducto> createState() => _FormularioProductoState();
}

class _FormularioProductoState extends State<_FormularioProducto> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _descripcion;
  late final TextEditingController _precio;
  late final TextEditingController _stock;
  late final TextEditingController _imagen;
  String? _categoriaId;
  bool _disponible = true;

  @override
  void initState() {
    super.initState();
    final p = widget.producto;
    _nombre = TextEditingController(text: (p?['nombre'] ?? '').toString());
    _descripcion = TextEditingController(text: (p?['descripcion'] ?? '').toString());
    _precio = TextEditingController(text: p?['precio']?.toString() ?? '');
    _stock = TextEditingController(text: p?['stock']?.toString() ?? '0');
    _imagen = TextEditingController(text: (p?['imagen_url'] ?? '').toString());
    _categoriaId = p?['categoria_id'] as String?;
    if (_categoriaId == null && widget.categorias.isNotEmpty) {
      _categoriaId = widget.categorias.first['id'] as String;
    }
    _disponible = p?['disponible'] != false;
  }

  @override
  void dispose() {
    _nombre.dispose();
    _descripcion.dispose();
    _precio.dispose();
    _stock.dispose();
    _imagen.dispose();
    super.dispose();
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) return;
    final precio = double.parse(_precio.text.trim().replaceAll(',', '.'));
    final stock = int.parse(_stock.text.trim());
    Navigator.of(context).pop({
      'nombre': _nombre.text.trim(),
      'descripcion': _descripcion.text.trim(),
      'precio': precio,
      'stock': stock,
      'imagen_url': _imagen.text.trim(),
      'categoria_id': _categoriaId,
      'disponible': _disponible,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.producto == null ? 'Agregar producto' : 'Editar producto'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre del producto'),
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Escribe un nombre valido'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _categoriaId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: widget.categorias.map((c) => DropdownMenuItem<String>(
                    value: c['id'] as String,
                    child: Text((c['nombre'] ?? '').toString()),
                  )).toList(),
                  onChanged: (v) => setState(() { _categoriaId = v; }),
                  validator: (v) => v == null ? 'Selecciona una categoria' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descripcion,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Descripcion (opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _precio,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Precio MXN'),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                    return n == null || !n.isFinite || n < 0
                        ? 'Ingresa un precio valido'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _stock,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Existencias'),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return n == null || n < 0 ? 'Ingresa existencias validas' : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _imagen,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'URL de imagen (opcional)'),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    final uri = Uri.tryParse(text);
                    return (uri != null && uri.hasScheme &&
                            (uri.scheme == 'https' || uri.scheme == 'http') &&
                            uri.host.isNotEmpty)
                        ? null
                        : 'Usa una URL http o https valida';
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mostrar en el menu'),
                  value: _disponible,
                  onChanged: (v) => setState(() { _disponible = v; }),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: widget.categorias.isEmpty ? null : _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

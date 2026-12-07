import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'admin_resumen.dart';
import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/producto_entity.dart';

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
  String _filtro = 'Todos';
  bool _eliminando = false;

  int _stock(Map<String, dynamic> producto) {
    return (producto['stock'] as num?)?.toInt() ?? 0;
  }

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
          .select(
              'id, nombre, descripcion, precio, stock, disponible, imagen_url, categoria_id, dias_disponibles')
          .order('nombre');
      return _DatosCatalogo(
        categorias:
            categorias.map((c) => Map<String, dynamic>.from(c)).toList(),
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
    if (!disponible && _stock(producto) <= 0) {
      _mensaje(
        'No se puede mostrar en el menú con stock en 0. Agrega existencias primero.',
        error: true,
      );
      return;
    }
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
      _mensaje(disponible
          ? 'Producto ocultado.'
          : 'Producto disponible nuevamente.');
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

  Future<void> _eliminarProducto(
    Map<String, dynamic> producto,
  ) async {
    if (_eliminando) return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar producto'),
        content: Text(
          '¿Deseas eliminar "${producto['nombre']}" '
          'definitivamente?\n\n'
          'Esta acción no se puede deshacer. '
          'Los productos vinculados a pedidos históricos '
          'no podrán eliminarse.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (!mounted || confirmar != true || _eliminando) {
      return;
    }

    setState(() => _eliminando = true);

    try {
      final eliminados = await _supabase
          .from('productos')
          .delete()
          .eq('id', producto['id'] as String)
          .select('id');

      if (eliminados.length != 1) {
        _mensaje(
          'No se pudo eliminar. Revisa los permisos '
          'o si el producto todavía existe.',
          error: true,
        );
        _recargar();
        return;
      }

      _mensaje('Producto eliminado correctamente.');
      _recargar();
    } on PostgrestException catch (error) {
      if (error.code == '23503') {
        _mensaje(
          'Este producto está vinculado a pedidos. '
          'Puedes ocultarlo del catálogo.',
          error: true,
        );
      } else {
        debugPrint('Error al eliminar producto: $error');
        _mensaje(
          'No se pudo eliminar el producto.',
          error: true,
        );
      }
    } catch (error) {
      debugPrint('Error al eliminar producto: $error');
      _mensaje(
        'Ocurrió un error al eliminar el producto.',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => _eliminando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Productos e inventario'),
        actions: [
          IconButton(
            tooltip: 'Actualizar catálogo',
            onPressed: _eliminando ? null : _recargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<_DatosCatalogo>(
          future: _datosFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 52,
                        color: AppColors.primaryOf(context),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'No pudimos consultar los productos.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _recargar,
                        child: const Text('Volver a intentar'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final datos = snapshot.data!;
            final todos = datos.productos;

            final disponibles = todos
                .where(
                  (p) => p['disponible'] == true && _stock(p) > 0,
                )
                .length;

            final stockBajo = todos
                .where(
                  (p) => _stock(p) > 0 && _stock(p) <= 5,
                )
                .length;

            final agotados = todos
                .where(
                  (p) => _stock(p) <= 0,
                )
                .length;

            final texto = _busqueda.text.trim().toLowerCase();

            final productos = todos.where((p) {
              final nombre = (p['nombre'] ?? '').toString().toLowerCase();

              final descripcion =
                  (p['descripcion'] ?? '').toString().toLowerCase();

              final coincideBusqueda =
                  nombre.contains(texto) || descripcion.contains(texto);

              final coincideFiltro = switch (_filtro) {
                'Disponibles' => p['disponible'] == true && _stock(p) > 0,
                'Ocultos' => p['disponible'] != true,
                'Stock bajo' => _stock(p) > 0 && _stock(p) <= 5,
                'Agotados' => _stock(p) <= 0,
                _ => true,
              };

              return coincideBusqueda && coincideFiltro;
            }).toList();

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: productos.isEmpty ? 2 : productos.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AdminResumen(
                        indicadorSeleccionado: switch (_filtro) {
                          'Todos' => 0,
                          'Disponibles' => 1,
                          'Stock bajo' => 2,
                          'Agotados' => 3,
                          _ => null,
                        },
                        onIndicadorSeleccionado: (index) {
                          setState(() {
                            _filtro = [
                              'Todos',
                              'Disponibles',
                              'Stock bajo',
                              'Agotados',
                            ][index];
                          });
                        },
                        titulo: 'Control de inventario',
                        subtitulo: 'Administra tu catálogo y existencias',
                        descripcion: '${todos.length} productos registrados',
                        icono: Icons.inventory_2_outlined,
                        indicadores: [
                          (
                            'Productos',
                            todos.length,
                            Icons.inventory_2_outlined,
                            AppColors.primaryOf(context),
                          ),
                          (
                            'Disponibles',
                            disponibles,
                            Icons.check_circle_outline,
                            AppColors.successOf(context),
                          ),
                          (
                            'Stock bajo',
                            stockBajo,
                            Icons.warning_amber_rounded,
                            AppColors.warningOf(context),
                          ),
                          (
                            'Agotados',
                            agotados,
                            Icons.remove_shopping_cart,
                            AppColors.errorOf(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: _eliminando
                              ? null
                              : () => _abrirFormulario(datos),
                          icon: const Icon(Icons.add),
                          label: const Text('Agregar producto'),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Gestión de productos',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _busqueda,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Buscar productos',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final filtro in [
                            'Todos',
                            'Disponibles',
                            'Ocultos',
                            'Stock bajo',
                            'Agotados',
                          ])
                            FilterChip(
                              label: Text(filtro),
                              selected: _filtro == filtro,
                              selectedColor: AppColors.isDark(context)
                                  ? AppColors.primaryContainerDark
                                  : AppColors.primary,
                              backgroundColor:
                                  AppColors.surfaceVariantOf(context),
                              checkmarkColor: Colors.white,
                              labelStyle: TextStyle(
                                color: _filtro == filtro
                                    ? Colors.white
                                    : AppColors.textPrimaryOf(context),
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _filtro = filtro;
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${productos.length} productos encontrados',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  );
                }

                if (productos.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 48,
                          color: AppColors.textSecondaryOf(context),
                        ),
                        const SizedBox(height: 12),
                        const Text('No hay productos para mostrar.'),
                      ],
                    ),
                  );
                }

                return _tarjetaProducto(
                  datos,
                  productos[index - 1],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _tarjetaProducto(
    _DatosCatalogo datos,
    Map<String, dynamic> producto,
  ) {
    final disponible = producto['disponible'] == true;
    final stock = _stock(producto);
    final precio = double.tryParse('${producto['precio']}') ?? 0;
    final url = (producto['imagen_url'] ?? '').toString();

    final estado = !disponible
        ? 'Oculto'
        : stock <= 0
            ? 'Agotado'
            : 'Disponible';

    final colorEstado = !disponible
        ? AppColors.textSecondaryOf(context)
        : stock <= 0
            ? AppColors.errorOf(context)
            : AppColors.successOf(context);

    final imagenVacia = ColoredBox(
      color: AppColors.surfaceVariantOf(context),
      child: Center(
        child: Icon(
          Icons.restaurant_menu,
          color: AppColors.primaryOf(context),
          size: 32,
        ),
      ),
    );

    return Card(
      color: AppColors.surfaceOf(context),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.dividerOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: url.isEmpty
                        ? imagenVacia
                        : Image.network(
                            url,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => imagenVacia,
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${producto['nombre']}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _nombreCategoria(
                          datos,
                          producto['categoria_id'] as String?,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '\$${precio.toStringAsFixed(2)} MXN',
                        style: TextStyle(
                          color: AppColors.primaryOf(context),
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: AppColors.dividerOf(context)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Stock: $stock unidades',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: stock <= 0
                        ? AppColors.errorOf(context)
                        : stock <= 5
                            ? AppColors.warningOf(context)
                            : AppColors.textPrimaryOf(context),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colorEstado.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    estado,
                    style: TextStyle(
                      color: colorEstado,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Builder(
                  builder: (_) {
                    final dias = ProductoEntity.normalizarDias(
                      producto['dias_disponibles'],
                    );
                    final esEspecifico = dias.length < 5;
                    final colorDias = esEspecifico
                        ? AppColors.primaryOf(context)
                        : AppColors.textSecondaryOf(context);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colorDias.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 13,
                            color: colorDias,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            ProductoEntity.formatearDias(dias),
                            style: TextStyle(
                              color: colorDias,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _eliminando
                      ? null
                      : () => _abrirFormulario(
                            datos,
                            actual: producto,
                          ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _eliminando ? null : () => _eliminarProducto(producto),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorOf(context),
                    side: BorderSide(
                      color: AppColors.errorOf(context),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Eliminar'),
                ),
                TextButton.icon(
                  onPressed:
                      _eliminando ? null : () => _cambiarVisibilidad(producto),
                  icon: Icon(
                    disponible
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  label: Text(
                    disponible ? 'Ocultar' : 'Mostrar',
                  ),
                ),
              ],
            ),
          ],
        ),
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
  late Set<int> _diasSeleccionados;
  String? _errorDias;

  bool get _todosLosDias => ProductoEntity.todosLosDiasHabiles
      .every(_diasSeleccionados.contains);

  @override
  void initState() {
    super.initState();
    final p = widget.producto;
    _nombre = TextEditingController(text: (p?['nombre'] ?? '').toString());
    _descripcion =
        TextEditingController(text: (p?['descripcion'] ?? '').toString());
    _precio = TextEditingController(text: p?['precio']?.toString() ?? '');
    _stock = TextEditingController(text: p?['stock']?.toString() ?? '0');
    _imagen = TextEditingController(text: (p?['imagen_url'] ?? '').toString());
    _categoriaId = p?['categoria_id'] as String?;
    if (_categoriaId == null && widget.categorias.isNotEmpty) {
      _categoriaId = widget.categorias.first['id'] as String;
    }
    _disponible = p?['disponible'] != false &&
        ((p?['stock'] as num?)?.toInt() ?? 0) > 0;
    _diasSeleccionados = ProductoEntity.normalizarDias(
      p?['dias_disponibles'],
    ).toSet();
  }

  bool get _sinStock => (int.tryParse(_stock.text.trim()) ?? 0) <= 0;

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
    final formValido = _formKey.currentState!.validate();
    if (_diasSeleccionados.isEmpty) {
      setState(() {
        _errorDias = 'Selecciona al menos un día de venta';
      });
      return;
    }
    if (!formValido) return;
    final precio = double.parse(_precio.text.trim().replaceAll(',', '.'));
    final stock = int.parse(_stock.text.trim());
    final disponibleFinal = stock <= 0 ? false : _disponible;
    final diasOrdenados = _diasSeleccionados.toList()..sort();
    Navigator.of(context).pop({
      'nombre': _nombre.text.trim(),
      'descripcion': _descripcion.text.trim(),
      'precio': precio,
      'stock': stock,
      'imagen_url': _imagen.text.trim(),
      'categoria_id': _categoriaId,
      'disponible': disponibleFinal,
      'dias_disponibles': diasOrdenados,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
          widget.producto == null ? 'Agregar producto' : 'Editar producto'),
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
                  decoration:
                      const InputDecoration(labelText: 'Nombre del producto'),
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Escribe un nombre valido'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _categoriaId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: widget.categorias
                      .map((c) => DropdownMenuItem<String>(
                            value: c['id'] as String,
                            child: Text((c['nombre'] ?? '').toString()),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _categoriaId = v;
                  }),
                  validator: (v) =>
                      v == null ? 'Selecciona una categoria' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descripcion,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Descripcion (opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _precio,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Precio MXN'),
                  validator: (v) {
                    final n =
                        double.tryParse((v ?? '').trim().replaceAll(',', '.'));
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
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    setState(() {
                      if (n != null && n <= 0) {
                        _disponible = false;
                      }
                    });
                  },
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return n == null || n < 0
                        ? 'Ingresa existencias validas'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _imagen,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                      labelText: 'URL de imagen (opcional)'),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    final uri = Uri.tryParse(text);
                    return (uri != null &&
                            uri.hasScheme &&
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
                  subtitle: _sinStock
                      ? const Text(
                          'Se desactiva automáticamente cuando las existencias son 0.',
                          style: TextStyle(fontSize: 12),
                        )
                      : null,
                  value: _sinStock ? false : _disponible,
                  onChanged: _sinStock
                      ? null
                      : (v) => setState(() {
                            _disponible = v;
                          }),
                ),
                const Divider(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Se vende todos los días (L-V)'),
                  subtitle: Text(
                    _diasSeleccionados.isEmpty
                        ? 'Ningún día seleccionado'
                        : ProductoEntity.formatearDias(
                            _diasSeleccionados.toList()..sort(),
                          ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: _todosLosDias,
                  onChanged: (v) => setState(() {
                    _errorDias = null;
                    if (v) {
                      _diasSeleccionados =
                          ProductoEntity.todosLosDiasHabiles.toSet();
                    } else {
                      _diasSeleccionados = {DateTime.monday};
                    }
                  }),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ProductoEntity.todosLosDiasHabiles.map((dia) {
                      final seleccionado = _diasSeleccionados.contains(dia);
                      return FilterChip(
                        label: Text(
                          ProductoEntity.nombresCortosDias[dia] ?? '$dia',
                        ),
                        selected: seleccionado,
                        onSelected: (activo) => setState(() {
                          _errorDias = null;
                          if (activo) {
                            _diasSeleccionados.add(dia);
                          } else {
                            _diasSeleccionados.remove(dia);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ),
                if (_errorDias != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _errorDias!,
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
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

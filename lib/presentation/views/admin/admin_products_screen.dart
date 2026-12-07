import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/producto_entity.dart';
import '../../widgets/photo_selector.dart';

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
    if (payload == null || !mounted) return;

    try {
      final foto = payload.remove('_foto_local') as SelectedPhoto?;
      if (foto != null) {
        payload['imagen_url'] = await foto.upload('fotos-productos');
      }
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
          scrollable: true,
          icon: Icon(
            Icons.visibility_off_outlined,
            color: AppColors.primaryOf(ctx),
            size: 32,
          ),
          title: const Text('Ocultar producto', textAlign: TextAlign.center),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('¿Quieres retirar este producto del menú?'),
                const SizedBox(height: 12),
                _FichaConfirmacionProducto(producto: producto),
                const SizedBox(height: 12),
                const Text(
                  'El registro se conservará y podrás volver a mostrarlo '
                  'cuando tenga existencias.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: const Text('Ocultar'),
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
        scrollable: true,
        icon: Icon(
          Icons.delete_outline,
          color: AppColors.errorOf(ctx),
          size: 34,
        ),
        title: const Text('Eliminar producto', textAlign: TextAlign.center),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('¿Estás seguro de que deseas eliminar este producto?'),
              const SizedBox(height: 16),
              _FichaConfirmacionProducto(producto: producto, peligro: true),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.errorOf(ctx),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Esta acción es permanente y no se puede deshacer. '
                      'Los productos vinculados a pedidos históricos '
                      'no podrán eliminarse.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Eliminar'),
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
    return FutureBuilder<_DatosCatalogo>(
      future: _datosFuture,
      builder: (context, snapshot) {
        final listo = snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError &&
            snapshot.hasData;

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
          body: SafeArea(child: _contenido(snapshot)),
          floatingActionButton: listo
              ? FloatingActionButton.extended(
                  heroTag: 'admin_agregar_producto',
                  shape: const StadiumBorder(),
                  backgroundColor: AppColors.isDark(context)
                      ? AppColors.primaryContainerDark
                      : AppColors.primary,
                  foregroundColor: Colors.white,
                  onPressed: _eliminando
                      ? null
                      : () => _abrirFormulario(snapshot.data!),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar producto'),
                )
              : null,
        );
      },
    );
  }

  Widget _contenido(AsyncSnapshot<_DatosCatalogo> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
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
    final disponibles =
        todos.where((p) => p['disponible'] == true && _stock(p) > 0).length;
    final stockBajo =
        todos.where((p) => _stock(p) > 0 && _stock(p) <= 5).length;
    final agotados = todos.where((p) => _stock(p) <= 0).length;
    final texto = _busqueda.text.trim().toLowerCase();

    final productos = todos.where((p) {
      final nombre = (p['nombre'] ?? '').toString().toLowerCase();
      final descripcion = (p['descripcion'] ?? '').toString().toLowerCase();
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: productos.isEmpty ? 2 : productos.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buscador(),
              const SizedBox(height: 16),
              _resumenCompacto(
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
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Productos registrados',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${productos.length} de ${todos.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _filtrosCatalogo(),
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
                if (_busqueda.text.isNotEmpty || _filtro != 'Todos')
                  TextButton(
                    onPressed: () => setState(() {
                      _busqueda.clear();
                      _filtro = 'Todos';
                    }),
                    child: const Text('Limpiar filtros'),
                  ),
              ],
            ),
          );
        }

        return _tarjetaProducto(datos, productos[index - 1]);
      },
    );
  }

  Widget _resumenCompacto({
    required List<(String, int, IconData, Color)> indicadores,
    required int? indicadorSeleccionado,
    required ValueChanged<int> onIndicadorSeleccionado,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Resumen general',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final escala = MediaQuery.textScalerOf(context).scale(1);
            final columnas =
                constraints.maxWidth >= 300 && escala <= 1.3 ? 4 : 2;
            return GridView.count(
              crossAxisCount: columnas,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: 82.0 + (escala > 1 ? (escala - 1) * 42 : 0.0),
              children: [
                for (final (index, item) in indicadores.indexed)
                  Card(
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    color: AppColors.surfaceOf(context),
                    surfaceTintColor: Colors.transparent,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: indicadorSeleccionado == index
                            ? item.$4
                            : AppColors.dividerOf(context),
                        width: indicadorSeleccionado == index ? 1.5 : 1,
                      ),
                    ),
                    child: Semantics(
                      button: true,
                      selected: indicadorSeleccionado == index,
                      child: InkWell(
                        onTap: () => onIndicadorSeleccionado(index),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(item.$3, size: 16, color: item.$4),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        '${item.$2}',
                                        style: TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.bold,
                                          color: item.$4,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                item.$1,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buscador() {
    return TextField(
      controller: _busqueda,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Buscar productos',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _busqueda.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpiar búsqueda',
                onPressed: () => setState(() => _busqueda.clear()),
                icon: const Icon(Icons.close),
              ),
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceVariantOf(context),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide(color: AppColors.dividerOf(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide(color: AppColors.primaryOf(context)),
        ),
      ),
    );
  }

  Widget _filtrosCatalogo() {
    final seleccionado = AppColors.isDark(context)
        ? AppColors.primaryContainerDark
        : AppColors.primary;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filtro in [
            'Todos',
            'Disponibles',
            'Ocultos',
            'Stock bajo',
            'Agotados',
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(filtro),
                selected: _filtro == filtro,
                selectedColor: seleccionado,
                backgroundColor: AppColors.surfaceOf(context),
                checkmarkColor: Colors.white,
                side: BorderSide(
                  color: _filtro == filtro
                      ? seleccionado
                      : AppColors.dividerOf(context),
                ),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _filtro == filtro
                      ? Colors.white
                      : AppColors.textSecondaryOf(context),
                ),
                onSelected: (_) => setState(() => _filtro = filtro),
              ),
            ),
        ],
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
    final url = (producto['imagen_url'] ?? '').toString().trim();
    final dias = ProductoEntity.normalizarDias(producto['dias_disponibles']);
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
    final colorStock = stock <= 0
        ? AppColors.errorOf(context)
        : stock <= 5
            ? AppColors.warningOf(context)
            : AppColors.successOf(context);
    final colorDias = dias.length < 5
        ? AppColors.primaryOf(context)
        : AppColors.textSecondaryOf(context);

    final imagenVacia = ColoredBox(
      color: AppColors.surfaceVariantOf(context),
      child: Center(
        child: Icon(
          Icons.restaurant_menu,
          color: AppColors.primaryOf(context),
          size: 30,
        ),
      ),
    );

    return Card(
      color: AppColors.surfaceOf(context),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.dividerOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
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
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${producto['nombre']}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _nombreCategoria(
                            datos, producto['categoria_id'] as String?),
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '\$${precio.toStringAsFixed(2)} MXN',
                        style: TextStyle(
                          color: AppColors.primaryOf(context),
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                _opcionesProducto(datos, producto),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _etiquetaProducto(
                    'Stock: $stock', colorStock, Icons.inventory_2_outlined),
                _etiquetaProducto(
                  estado,
                  colorEstado,
                  !disponible
                      ? Icons.visibility_off_outlined
                      : stock <= 0
                          ? Icons.remove_shopping_cart_outlined
                          : Icons.check_circle_outline,
                ),
                _etiquetaProducto(
                  ProductoEntity.formatearDias(dias),
                  colorDias,
                  Icons.calendar_today_outlined,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _etiquetaProducto(String texto, Color color, IconData icono) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            texto,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _opcionesProducto(
    _DatosCatalogo datos,
    Map<String, dynamic> producto,
  ) {
    final disponible = producto['disponible'] == true;
    return PopupMenuButton<String>(
      enabled: !_eliminando,
      tooltip: 'Opciones del producto',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: const Icon(Icons.more_vert),
      onSelected: (opcion) async {
        switch (opcion) {
          case 'editar':
            await _abrirFormulario(datos, actual: producto);
            break;
          case 'visibilidad':
            await _cambiarVisibilidad(producto);
            break;
          case 'eliminar':
            await _eliminarProducto(producto);
            break;
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'editar',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit_outlined),
            title: Text('Editar producto'),
          ),
        ),
        PopupMenuItem(
          value: 'visibilidad',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              disponible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            title: Text(disponible ? 'Ocultar producto' : 'Mostrar producto'),
          ),
        ),
        PopupMenuItem(
          value: 'eliminar',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                Icon(Icons.delete_outline, color: AppColors.errorOf(context)),
            title: Text(
              'Eliminar producto',
              style: TextStyle(color: AppColors.errorOf(context)),
            ),
          ),
        ),
      ],
    );
  }
}

class _FichaConfirmacionProducto extends StatelessWidget {
  final Map<String, dynamic> producto;
  final bool peligro;

  const _FichaConfirmacionProducto({
    required this.producto,
    this.peligro = false,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        peligro ? AppColors.errorOf(context) : AppColors.primaryOf(context);
    final precio = (producto['precio'] as num?)?.toDouble() ?? 0;
    final stock = (producto['stock'] as num?)?.toInt() ?? 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (producto['nombre'] ?? '').toString(),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          Text('\$${precio.toStringAsFixed(2)} MXN'),
          const SizedBox(height: 3),
          Text('Existencias: $stock'),
        ],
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
  SelectedPhoto? _foto;
  String? _categoriaId;
  bool _disponible = true;
  late Set<int> _diasSeleccionados;
  String? _errorDias;

  bool get _todosLosDias =>
      ProductoEntity.todosLosDiasHabiles.every(_diasSeleccionados.contains);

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
    _disponible =
        p?['disponible'] != false && ((p?['stock'] as num?)?.toInt() ?? 0) > 0;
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
      if (_foto != null) '_foto_local': _foto,
      'categoria_id': _categoriaId,
      'disponible': disponibleFinal,
      'dias_disponibles': diasOrdenados,
    });
  }

  Widget _seccion(String titulo, IconData icono) {
    return Row(
      children: [
        Icon(icono, size: 18, color: AppColors.primaryOf(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ),
      ],
    );
  }

  InputDecoration _campo(String etiqueta, IconData icono) {
    return InputDecoration(
      labelText: etiqueta,
      prefixIcon: Icon(icono, size: 20),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editando = widget.producto != null;
    final primario = AppColors.primaryOf(context);
    final secundario = AppColors.textSecondaryOf(context);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      icon: Icon(
        editando ? Icons.edit_outlined : Icons.add_box_outlined,
        color: primario,
        size: 34,
      ),
      title: Text(
        editando ? 'Editar producto' : 'Agregar producto',
        textAlign: TextAlign.center,
      ),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editando
                    ? 'Actualiza la información, existencias y días de venta.'
                    : 'Registra un producto y configura su disponibilidad.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                'Desliza para ver todas las opciones.',
                style: TextStyle(fontSize: 12, color: secundario),
              ),
              const SizedBox(height: 18),
              _seccion('Información del producto', Icons.restaurant_menu),
              const SizedBox(height: 10),
              TextFormField(
                controller: _nombre,
                decoration: _campo('Nombre del producto', Icons.restaurant),
                validator: (v) => (v ?? '').trim().length < 2
                    ? 'Escribe un nombre válido'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _categoriaId,
                isExpanded: true,
                decoration: _campo('Categoría', Icons.category_outlined),
                items: widget.categorias
                    .map((c) => DropdownMenuItem<String>(
                          value: c['id'] as String,
                          child: Text(
                            (c['nombre'] ?? '').toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) => setState(() {
                  _categoriaId = v;
                }),
                validator: (v) => v == null ? 'Selecciona una categoría' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descripcion,
                maxLines: 2,
                decoration: _campo('Descripción (opcional)', Icons.notes),
              ),
              const SizedBox(height: 12),
              PhotoSelector(
                photo: _foto,
                url: _imagen.text.trim(),
                onChanged: (foto) => setState(() {
                  _foto = foto;
                  _imagen.clear();
                }),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _imagen,
                onChanged: (_) => setState(() => _foto = null),
                keyboardType: TextInputType.url,
                decoration:
                    _campo('URL de imagen (opcional)', Icons.image_outlined),
                validator: (v) {
                  final text = (v ?? '').trim();
                  if (text.isEmpty) return null;
                  final uri = Uri.tryParse(text);
                  return (uri != null &&
                          uri.hasScheme &&
                          (uri.scheme == 'https' || uri.scheme == 'http') &&
                          uri.host.isNotEmpty)
                      ? null
                      : 'Usa una URL http o https válida';
                },
              ),
              const SizedBox(height: 20),
              _seccion('Precio e inventario', Icons.inventory_2_outlined),
              const SizedBox(height: 10),
              TextFormField(
                controller: _precio,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: _campo('Precio MXN', Icons.attach_money),
                validator: (v) {
                  final n =
                      double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                  return n == null || !n.isFinite || n < 0
                      ? 'Ingresa un precio válido'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _stock,
                keyboardType: TextInputType.number,
                decoration: _campo('Existencias', Icons.inventory_2_outlined),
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
                      ? 'Ingresa existencias válidas'
                      : null;
                },
              ),
              const SizedBox(height: 20),
              _seccion('Disponibilidad', Icons.calendar_today_outlined),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.dividerOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mostrar en el menú',
                          style: TextStyle(fontSize: 14)),
                      subtitle: Text(
                        _sinStock
                            ? 'Agrega existencias para habilitar esta opción.'
                            : 'Permite que aparezca en el catálogo según sus días de venta.',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: _sinStock ? false : _disponible,
                      onChanged: _sinStock
                          ? null
                          : (v) => setState(() {
                                _disponible = v;
                              }),
                    ),
                    const Divider(height: 20),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Todos los días (L-V)',
                          style: TextStyle(fontSize: 14)),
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
                    const SizedBox(height: 8),
                    const Text(
                      'Días de venta',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: ProductoEntity.todosLosDiasHabiles.map((dia) {
                        final seleccionado = _diasSeleccionados.contains(dia);
                        return FilterChip(
                          label: Text(
                              ProductoEntity.nombresCortosDias[dia] ?? '$dia'),
                          labelStyle: const TextStyle(fontSize: 12),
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
                    if (_errorDias != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _errorDias!,
                          style: TextStyle(
                              color: AppColors.errorOf(context), fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.categorias.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'No hay categorías disponibles para registrar el producto.',
                    style: TextStyle(
                        color: AppColors.errorOf(context), fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: widget.categorias.isEmpty ? null : _guardar,
          icon: Icon(editando ? Icons.save_outlined : Icons.add, size: 18),
          label: Text(editando ? 'Guardar cambios' : 'Agregar'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/producto_entity.dart';
import '../../viewmodels/cart_viewmodel.dart';
import '../../viewmodels/menu_viewmodel.dart';

/// Menu real de Supabase estilo Rappi: buscador, Menu del Dia,
/// carrusel de categorias con salto automatico y lista de productos.
class MenuScreen extends ConsumerStatefulWidget {
  const MenuScreen({super.key});

  @override
  ConsumerState<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends ConsumerState<MenuScreen> {
  final _busqueda = TextEditingController();
  final _scrollController = ScrollController();
  final _productosSectionKey = GlobalKey();

  @override
  void dispose() {
    _busqueda.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _abrirDetalle(ProductoEntity producto) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProductDetailSheet(producto: producto),
    );
  }

  void _seleccionarCategoria(String id) {
    ref.read(menuViewModelProvider.notifier).selectCategory(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetContext = _productosSectionKey.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          alignment: 0.02,
        );
      }
    });
  }

  String _nombreCategoria(
    ProductoEntity producto,
    List<CategoriaEntity> categorias,
  ) {
    for (final c in categorias) {
      if (c.id == producto.categoriaId) return c.nombre;
    }
    return 'Cafetería';
  }

  String? _nombreCategoriaActiva(
    String selectedId,
    List<CategoriaEntity> categorias,
  ) {
    if (selectedId == 'todos') return null;
    for (final c in categorias) {
      if (c.id == selectedId) return c.nombre;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(menuViewModelProvider);
    final productos = estado.productosFiltrados;
    final carrito = ref.watch(cartViewModelProvider);

    final primary = AppColors.primaryOf(context);
    final textPrimary = AppColors.textPrimaryOf(context);
    final textSecondary = AppColors.textSecondaryOf(context);
    final warning = AppColors.warningOf(context);
    final esBusqueda = _busqueda.text.trim().isNotEmpty;

    final List<ProductoEntity> disponiblesHoy =
        estado.productos.where((p) => p.estaDisponibleHoy()).toList();
    final List<ProductoEntity> especialesHoy =
        disponiblesHoy.where((p) => !p.esTodosLosDias).toList();
    final hayEspecialesHoy = especialesHoy.isNotEmpty;
    final List<ProductoEntity> conStockHoy =
        disponiblesHoy.where((p) => p.stock > 0).toList();
    final List<ProductoEntity> menuDelDia = hayEspecialesHoy
        ? especialesHoy
        : (conStockHoy.isNotEmpty ? conStockHoy : disponiblesHoy)
            .take(4)
            .toList();

    final categoriaActiva = _nombreCategoriaActiva(
      estado.selectedCategoriaId,
      estado.categorias,
    );

    return RefreshIndicator(
      color: primary,
      onRefresh: () => ref.read(menuViewModelProvider.notifier).refresh(),
      child: estado.isLoading
          ? const Center(child: CircularProgressIndicator())
          : estado.errorMessage != null
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(32),
                  children: [
                    const SizedBox(height: 110),
                    Icon(Icons.wifi_off_outlined, size: 56, color: primary),
                    const SizedBox(height: 18),
                    const Text(
                      'No pudimos consultar el menú.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () =>
                          ref.read(menuViewModelProvider.notifier).refresh(),
                      child: const Text('Volver a intentar'),
                    ),
                  ],
                )
              : ListView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    // 1. Buscador principal estilo píldora
                    TextField(
                      controller: _busqueda,
                      onChanged: (value) {
                        ref
                            .read(menuViewModelProvider.notifier)
                            .setSearchQuery(value);
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: '¿Qué se te antoja hoy?',
                        prefixIcon: Icon(Icons.search, color: primary),
                        suffixIcon: _busqueda.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _busqueda.clear();
                                  ref
                                      .read(menuViewModelProvider.notifier)
                                      .setSearchQuery('');
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close),
                              ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(
                            color: AppColors.dividerOf(context),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(color: primary, width: 1.8),
                        ),
                      ),
                    ),

                    // Alerta informativa de fines de semana
                    if (ProductoEntity.esFinDeSemana()) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: warning.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: warning, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Horario de lunes a viernes: los fines de semana no se pueden realizar pedidos.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Aviso rápido si hay artículos en el carrito
                    if (carrito.cantidadTotal > 0) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.shopping_bag_outlined,
                              size: 16,
                              color: primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${carrito.cantidadTotal} producto(s) en tu carrito · Abre la pestaña Carrito',
                                style: TextStyle(
                                  color: primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // 2. Sección "Menú del Día" (especiales del día o sugerencias)
                    if (!esBusqueda && menuDelDia.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            'Menú del Día',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              hayEspecialesHoy
                                  ? 'Especial de hoy'
                                  : 'Sugerencias',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (menuDelDia.length == 1)
                        _tarjetaMenuDelDia(
                          context,
                          menuDelDia.first,
                          estado.categorias,
                          anchoCompleto: true,
                        )
                      else
                        SizedBox(
                          height: 112,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: menuDelDia.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) => _tarjetaMenuDelDia(
                              context,
                              menuDelDia[index],
                              estado.categorias,
                            ),
                          ),
                        ),
                    ],

                    // 3. Sección "Categorías" (carrusel horizontal estilo Rappi)
                    if (!esBusqueda) ...[
                      const SizedBox(height: 22),
                      Text(
                        'Categorías',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 108,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _categoriaCard(
                              'todos',
                              'Todos',
                              '🍽️',
                              estado.selectedCategoriaId,
                            ),
                            for (final c in estado.categorias)
                              _categoriaCard(
                                c.id,
                                c.nombre,
                                c.icono,
                                estado.selectedCategoriaId,
                              ),
                          ],
                        ),
                      ),
                    ],

                    // 4. Sección "Productos" (mantiene diseño actual de tarjetas)
                    const SizedBox(height: 18),
                    Container(
                      key: _productosSectionKey,
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              categoriaActiva == null
                                  ? 'Productos'
                                  : 'Productos · $categoriaActiva',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          if (categoriaActiva != null)
                            TextButton(
                              onPressed: () => ref
                                  .read(menuViewModelProvider.notifier)
                                  .selectCategory('todos'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('Ver todos'),
                            )
                          else
                            Text(
                              '${productos.length}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),

                    if (productos.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: Column(
                          children: [
                            Icon(
                              Icons.restaurant_menu_outlined,
                              size: 54,
                              color: primary,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No encontramos productos disponibles',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else
                      for (var i = 0; i < productos.length; i++) ...[
                        _tarjetaProductoActual(
                          context,
                          productos[i],
                          estado.categorias,
                        ),
                        if (i < productos.length - 1)
                          const SizedBox(height: 8),
                      ],
                  ],
                ),
    );
  }

  Widget _tarjetaMenuDelDia(
    BuildContext context,
    ProductoEntity p,
    List<CategoriaEntity> categorias, {
    bool anchoCompleto = false,
  }) {
    final primary = AppColors.primaryOf(context);
    final textSecondary = AppColors.textSecondaryOf(context);
    final contenido = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: primary.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: InkWell(
        onTap: () => _abrirDetalle(p),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 84,
                  height: 84,
                  child: _foto(context, p.imagenUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      p.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      p.descripcion.isNotEmpty
                          ? p.descripcion
                          : _nombreCategoria(p, categorias),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '\$${p.precio.toStringAsFixed(2)} MXN',
                            style: TextStyle(
                              color: primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.add_circle_outline,
                          size: 20,
                          color: primary,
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

    if (anchoCompleto) return contenido;
    return SizedBox(width: 286, child: contenido);
  }

  Widget _categoriaCard(
    String id,
    String nombre,
    String icono,
    String seleccionado,
  ) {
    final activo = seleccionado == id;
    final primary = AppColors.primaryOf(context);
    final esOscuro = AppColors.isDark(context);
    final fondoCaja = activo
        ? (esOscuro ? AppColors.primaryContainerDark : AppColors.primary)
        : AppColors.surfaceVariantOf(context);

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _seleccionarCategoria(id),
        child: SizedBox(
          width: 82,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: fondoCaja,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: activo ? primary : AppColors.dividerOf(context),
                    width: activo ? 2 : 1,
                  ),
                ),
                child: Center(
                  child: Text(
                    icono,
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                nombre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.15,
                  fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
                  color: activo ? primary : AppColors.textPrimaryOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tarjeta de producto conservada tal cual en la app actual.
  Widget _tarjetaProductoActual(
    BuildContext context,
    ProductoEntity p,
    List<CategoriaEntity> categorias,
  ) {
    final primary = AppColors.primaryOf(context);
    final textSecondary = AppColors.textSecondaryOf(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _abrirDetalle(p),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 90,
                  width: 90,
                  child: _foto(context, p.imagenUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.nombre,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _nombreCategoria(p, categorias),
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                    if (p.descripcion.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        p.descripcion,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '\$${p.precio.toStringAsFixed(2)} MXN',
                            style: TextStyle(
                              color: primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          p.stock > 0 ? 'Stock: ${p.stock}' : 'Agotado',
                          style: TextStyle(
                            color: p.stock > 0
                                ? AppColors.successOf(context)
                                : AppColors.errorOf(context),
                            fontSize: 11,
                          ),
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
}

Widget _foto(BuildContext context, String url) {
  final placeholder = ColoredBox(
    color: AppColors.surfaceVariantOf(context),
    child: Center(
      child: Icon(
        Icons.restaurant,
        color: AppColors.primaryOf(context),
        size: 34,
      ),
    ),
  );
  if (url.isEmpty) return placeholder;
  return Image.network(
    url,
    fit: BoxFit.cover,
    errorBuilder: (_, __, ___) => placeholder,
  );
}

class _ProductDetailSheet extends ConsumerStatefulWidget {
  final ProductoEntity producto;
  const _ProductDetailSheet({required this.producto});

  @override
  ConsumerState<_ProductDetailSheet> createState() =>
      _ProductDetailSheetState();
}

class _ProductDetailSheetState extends ConsumerState<_ProductDetailSheet> {
  int _cantidad = 1;

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final total = p.precio * _cantidad;
    final stockDisponible = p.disponible && p.stock > 0;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.nombre,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (p.imagenUrl.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: _foto(context, p.imagenUrl),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              p.descripcion.isEmpty ? 'Producto de la cafetería' : p.descripcion,
            ),
            const SizedBox(height: 12),
            Text(
              'Disponibles: ${p.stock}',
              style: TextStyle(color: AppColors.textSecondaryOf(context)),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text(
                  'Cantidad',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _cantidad <= 1
                      ? null
                      : () => setState(() {
                            _cantidad--;
                          }),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  '$_cantidad',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: !stockDisponible || _cantidad >= p.stock
                      ? null
                      : () => setState(() {
                            _cantidad++;
                          }),
                  icon: Icon(
                    Icons.add_circle_outline,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: !stockDisponible
                  ? null
                  : () {
                      final agregado = ref
                          .read(cartViewModelProvider.notifier)
                          .agregar(p, cantidad: _cantidad);
                      final mensajes = ScaffoldMessenger.of(context);
                      Navigator.of(context).pop();
                      mensajes.showSnackBar(
                        SnackBar(
                          content: Text(
                            agregado
                                ? 'Agregado al carrito. Ve a la pestaña Carrito.'
                                : 'No hay existencias suficientes para esa cantidad.',
                          ),
                        ),
                      );
                    },
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(
                stockDisponible
                    ? 'Agregar · \$${total.toStringAsFixed(2)} MXN'
                    : 'Agotado',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

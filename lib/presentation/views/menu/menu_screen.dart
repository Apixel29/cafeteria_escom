import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/producto_entity.dart';
import '../../viewmodels/cart_viewmodel.dart';
import '../../viewmodels/menu_viewmodel.dart';

/// Menu real de Supabase, con busqueda, filtros y agregar al carrito.
class MenuScreen extends ConsumerStatefulWidget {
  const MenuScreen({super.key});

  @override
  ConsumerState<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends ConsumerState<MenuScreen> {
  final _busqueda = TextEditingController();

  @override
  void dispose() {
    _busqueda.dispose();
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

  String _nombreCategoria(ProductoEntity producto, List<CategoriaEntity> categorias) {
    for (final c in categorias) {
      if (c.id == producto.categoriaId) return c.nombre;
    }
    return 'Cafetería';
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(menuViewModelProvider);
    final productos = estado.productosFiltrados;
    final carrito = ref.watch(cartViewModelProvider);

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => ref.read(menuViewModelProvider.notifier).refresh(),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: TextField(
            controller: _busqueda,
            onChanged: (value) {
              ref.read(menuViewModelProvider.notifier).setSearchQuery(value);
              setState(() {});
            },
            decoration: InputDecoration(
              hintText: 'Buscar chilaquiles, tortas, café...',
              prefixIcon: const Icon(Icons.search, color: AppColors.primary),
              suffixIcon: _busqueda.text.isEmpty ? null : IconButton(
                onPressed: () {
                  _busqueda.clear();
                  ref.read(menuViewModelProvider.notifier).setSearchQuery('');
                  setState(() {});
                },
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _categoriaChip('todos', 'Todos', '🍽️', estado.selectedCategoriaId),
              for (final c in estado.categorias)
                _categoriaChip(c.id, c.nombre, c.icono, estado.selectedCategoriaId),
            ],
          ),
        ),
        if (carrito.cantidadTotal > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${carrito.cantidadTotal} producto(s) en tu carrito · Abre la pestaña Carrito',
              style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        Expanded(
          child: estado.isLoading
            ? const Center(child: CircularProgressIndicator())
            : estado.errorMessage != null
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(32),
                  children: [
                    const SizedBox(height: 110),
                    const Icon(Icons.wifi_off_outlined, size: 56, color: AppColors.primary),
                    const SizedBox(height: 18),
                    const Text('No pudimos consultar el menú.', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => ref.read(menuViewModelProvider.notifier).refresh(),
                      child: const Text('Volver a intentar'),
                    ),
                  ],
                )
              : productos.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 130),
                      Icon(Icons.restaurant_menu_outlined, size: 58, color: AppColors.primary),
                      SizedBox(height: 14),
                      Center(child: Text('No encontramos productos disponibles')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: productos.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final p = productos[index];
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
                                    child: _foto(p.imagenUrl),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(height: 3),
                                    Text(_nombreCategoria(p, estado.categorias),
                                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                    if (p.descripcion.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(p.descripcion, maxLines: 2, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                    ],
                                    const SizedBox(height: 7),
                                    Row(children: [
                                      Expanded(child: Text('\$${p.precio.toStringAsFixed(2)} MXN',
                                        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold))),
                                      Text(p.stock > 0 ? 'Stock: ${p.stock}' : 'Agotado',
                                        style: TextStyle(color: p.stock > 0 ? AppColors.success : AppColors.error, fontSize: 11)),
                                    ]),
                                  ],
                                )),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
        ),
      ]),
    );
  }

  Widget _categoriaChip(String id, String nombre, String icono, String seleccionado) {
    final activo = seleccionado == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: Text(icono),
        label: Text(nombre),
        selected: activo,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(color: activo ? Colors.white : AppColors.textPrimary),
        onSelected: (_) => ref.read(menuViewModelProvider.notifier).selectCategory(id),
      ),
    );
  }
}

Widget _foto(String url) {
  if (url.isEmpty) {
    return const ColoredBox(
      color: AppColors.surfaceVariant,
      child: Center(child: Icon(Icons.restaurant, color: AppColors.primary, size: 34)),
    );
  }
  return Image.network(
    url,
    fit: BoxFit.cover,
    errorBuilder: (_, __, ___) => const ColoredBox(
      color: AppColors.surfaceVariant,
      child: Center(child: Icon(Icons.restaurant, color: AppColors.primary, size: 34)),
    ),
  );
}

class _ProductDetailSheet extends ConsumerStatefulWidget {
  final ProductoEntity producto;
  const _ProductDetailSheet({required this.producto});

  @override
  ConsumerState<_ProductDetailSheet> createState() => _ProductDetailSheetState();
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
        padding: EdgeInsets.fromLTRB(22, 14, 22, MediaQuery.viewInsetsOf(context).bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.nombre, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (p.imagenUrl.isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(height: 150, width: double.infinity, child: _foto(p.imagenUrl)),
            ),
            const SizedBox(height: 12),
          ],
          Text(p.descripcion.isEmpty ? 'Producto de la cafetería' : p.descripcion),
          const SizedBox(height: 12),
          Text('Disponibles: ${p.stock}', style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          Row(children: [
            const Text('Cantidad', style: TextStyle(fontWeight: FontWeight.w600)),
            const Spacer(),
            IconButton(
              onPressed: _cantidad <= 1 ? null : () => setState(() { _cantidad--; }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$_cantidad', style: const TextStyle(fontWeight: FontWeight.bold)),
            IconButton(
              onPressed: !stockDisponible || _cantidad >= p.stock
                  ? null : () => setState(() { _cantidad++; }),
              icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
            ),
          ]),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: !stockDisponible ? null : () {
              final agregado = ref.read(cartViewModelProvider.notifier)
                  .agregar(p, cantidad: _cantidad);
              final mensajes = ScaffoldMessenger.of(context);
              Navigator.of(context).pop();
              mensajes.showSnackBar(SnackBar(content: Text(agregado
                  ? 'Agregado al carrito. Ve a la pestaña Carrito.'
                  : 'No hay existencias suficientes para esa cantidad.')));
            },
            icon: const Icon(Icons.add_shopping_cart),
            label: Text(stockDisponible
                ? 'Agregar · \$${total.toStringAsFixed(2)} MXN'
                : 'Agotado'),
          ),
        ]),
      ),
    );
  }
}

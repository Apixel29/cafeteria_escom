import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/producto_entity.dart';

/// Carrito temporal de la sesion actual. No contiene roles ni identificadores
/// de cuenta para la interfaz. La base de datos valida precios y stock al pagar.
class CartItem {
  final ProductoEntity producto;
  final int cantidad;

  const CartItem({required this.producto, required this.cantidad});

  double get subtotal => producto.precio * cantidad;

  CartItem copyWith({int? cantidad}) =>
      CartItem(producto: producto, cantidad: cantidad ?? this.cantidad);
}

class CartState {
  final List<CartItem> items;
  const CartState(this.items);

  int get cantidadTotal =>
      items.fold<int>(0, (total, item) => total + item.cantidad);
  double get totalEstimado =>
      items.fold<double>(0, (total, item) => total + item.subtotal);
  bool get estaVacio => items.isEmpty;
}

final cartViewModelProvider = StateNotifierProvider<CartViewModel, CartState>(
  (ref) => CartViewModel(),
);

class CartViewModel extends StateNotifier<CartState> {
  CartViewModel() : super(const CartState([]));

  /// Devuelve false si el producto ya no admite esa cantidad.
  bool agregar(ProductoEntity producto, {int cantidad = 1}) {
    if (!producto.disponible || cantidad < 1) return false;
    final index = state.items.indexWhere((item) => item.producto.id == producto.id);
    final actual = index < 0 ? 0 : state.items[index].cantidad;
    if (actual + cantidad > producto.stock) return false;

    final nuevos = [...state.items];
    if (index >= 0) {
      nuevos[index] = CartItem(producto: producto, cantidad: actual + cantidad);
    } else {
      nuevos.add(CartItem(producto: producto, cantidad: cantidad));
    }
    state = CartState(nuevos);
    return true;
  }

  void cambiarCantidad(String id, int cantidad) {
    final index = state.items.indexWhere((item) => item.producto.id == id);
    if (index < 0) return;
    if (cantidad <= 0) {
      quitar(id);
      return;
    }
    if (cantidad > state.items[index].producto.stock) return;
    final nuevos = [...state.items];
    nuevos[index] = nuevos[index].copyWith(cantidad: cantidad);
    state = CartState(nuevos);
  }

  void quitar(String id) {
    state = CartState(state.items.where((item) => item.producto.id != id).toList());
  }

  void limpiar() => state = const CartState([]);
}

import 'package:equatable/equatable.dart';

/// Entidad de dominio de un producto del menú.
class ProductoEntity extends Equatable {
  /// Días hábiles de operación de la cafetería (1 = Lun .. 5 = Vie).
  static const List<int> todosLosDiasHabiles = [1, 2, 3, 4, 5];

  static const Map<int, String> nombresCortosDias = {
    1: 'Lun',
    2: 'Mar',
    3: 'Mié',
    4: 'Jue',
    5: 'Vie',
  };

  final String id;
  final String nombre;
  final String descripcion;
  final double precio;
  final String imagenUrl;
  final String categoriaId;
  final bool disponible;
  final int stock;
  final List<int> diasDisponibles;

  const ProductoEntity({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.precio,
    this.imagenUrl = '',
    required this.categoriaId,
    this.disponible = true,
    this.stock = 0,
    this.diasDisponibles = todosLosDiasHabiles,
  });

  /// Normaliza una lista o cadena de días provenientes de Supabase o SQLite.
  static List<int> normalizarDias(dynamic raw) {
    final dias = <int>{};
    if (raw is Iterable) {
      for (final item in raw) {
        final valor = item is num ? item.toInt() : int.tryParse(item.toString().trim());
        if (valor != null && valor >= DateTime.monday && valor <= DateTime.friday) {
          dias.add(valor);
        }
      }
    } else if (raw is String && raw.trim().isNotEmpty) {
      final limpio = raw.replaceAll('{', '').replaceAll('}', '');
      for (final parte in limpio.split(',')) {
        final valor = int.tryParse(parte.trim());
        if (valor != null && valor >= DateTime.monday && valor <= DateTime.friday) {
          dias.add(valor);
        }
      }
    }
    if (dias.isEmpty) return todosLosDiasHabiles;
    final ordenados = dias.toList()..sort();
    return ordenados;
  }

  /// Indica si la fecha dada cae en sábado o domingo.
  static bool esFinDeSemana([DateTime? fecha]) {
    final weekday = (fecha ?? DateTime.now()).weekday;
    return weekday == DateTime.saturday || weekday == DateTime.sunday;
  }

  /// Etiqueta legible para mostrar los días de venta en la UI.
  static String formatearDias(List<int> dias) {
    final normalizados = normalizarDias(dias);
    if (todosLosDiasHabiles.every(normalizados.contains)) {
      return 'Todos los días (L-V)';
    }
    final etiquetas = normalizados
        .map((d) => nombresCortosDias[d] ?? '$d')
        .toList();
    if (etiquetas.length == 1) {
      return 'Solo ${etiquetas.first}';
    }
    return etiquetas.join(', ');
  }

  /// Indica si el producto se vende los 5 días hábiles.
  bool get esTodosLosDias =>
      todosLosDiasHabiles.every(diasDisponibles.contains);

  /// Verifica si el producto debe mostrarse en el menú para un día ISO (1..7).
  /// En fin de semana (6..7) se muestran los productos de todos los días (L-V)
  /// y se ocultan los exclusivos de un día específico.
  bool estaDisponibleEnDia(int weekday) {
    if (weekday >= DateTime.monday && weekday <= DateTime.friday) {
      return diasDisponibles.contains(weekday);
    }
    return esTodosLosDias;
  }

  /// Verifica si el producto debe mostrarse hoy en el menú del cliente.
  bool estaDisponibleHoy([DateTime? fecha]) =>
      estaDisponibleEnDia((fecha ?? DateTime.now()).weekday);

  /// Verifica si el producto puede ser agregado al carrito.
  bool get puedeAgregarseAlCarrito => disponible && stock > 0;

  ProductoEntity copyWith({
    String? id,
    String? nombre,
    String? descripcion,
    double? precio,
    String? imagenUrl,
    String? categoriaId,
    bool? disponible,
    int? stock,
    List<int>? diasDisponibles,
  }) {
    return ProductoEntity(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      descripcion: descripcion ?? this.descripcion,
      precio: precio ?? this.precio,
      imagenUrl: imagenUrl ?? this.imagenUrl,
      categoriaId: categoriaId ?? this.categoriaId,
      disponible: disponible ?? this.disponible,
      stock: stock ?? this.stock,
      diasDisponibles: diasDisponibles ?? this.diasDisponibles,
    );
  }

  @override
  List<Object?> get props => [
        id,
        nombre,
        descripcion,
        precio,
        imagenUrl,
        categoriaId,
        disponible,
        stock,
        diasDisponibles,
      ];
}

/// Entidad de dominio de una categoría del menú.
class CategoriaEntity extends Equatable {
  final String id;
  final String nombre;
  final String icono;
  final int orden;

  const CategoriaEntity({
    required this.id,
    required this.nombre,
    required this.icono,
    required this.orden,
  });

  @override
  List<Object?> get props => [id, nombre, icono, orden];
}

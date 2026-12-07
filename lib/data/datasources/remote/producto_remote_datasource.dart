import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/categoria_model.dart';
import '../../models/producto_model.dart';

/// Contrato de acceso remoto para las categorias y el catalogo.
abstract class ProductoRemoteDataSource {
  Future<List<CategoriaModel>> getCategorias();
  Future<List<ProductoModel>> getProductos();
  Future<List<ProductoModel>> getProductosByCategoria(String categoriaId);
  Future<String> crearProducto(ProductoModel producto);
  Future<void> actualizarProducto(ProductoModel producto);
  Future<void> eliminarProducto(String id);
}

/// Fuente unica de verdad para el catalogo: Supabase.
/// El menu de cliente solo solicita productos visibles.
class ProductoRemoteDataSourceImpl implements ProductoRemoteDataSource {
  final SupabaseClient _supabase;

  ProductoRemoteDataSourceImpl({SupabaseClient? supabase})
      : _supabase = supabase ?? Supabase.instance.client;

  CategoriaModel _categoriaDesdeFila(Map<String, dynamic> fila) {
    return CategoriaModel.fromJson({
      'id': fila['id']?.toString() ?? '',
      'nombre': fila['nombre'] ?? '',
      'icono': fila['icono'] ?? '🍽️',
      'orden': fila['orden'] ?? 0,
    });
  }

  ProductoModel _productoDesdeFila(Map<String, dynamic> fila) {
    return ProductoModel.fromJson({
      'id': fila['id']?.toString() ?? '',
      'nombre': fila['nombre'] ?? '',
      'descripcion': fila['descripcion'] ?? '',
      'precio': fila['precio'] ?? 0,
      'imagenUrl': fila['imagen_url'] ?? '',
      'categoriaId': fila['categoria_id']?.toString() ?? '',
      'disponible': fila['disponible'] ?? false,
      'stock': fila['stock'] ?? 0,
      'dias_disponibles': fila['dias_disponibles'],
    });
  }

  Map<String, dynamic> _productoParaGuardar(ProductoModel producto) {
    return {
      'nombre': producto.nombre,
      'descripcion': producto.descripcion,
      'precio': producto.precio,
      'imagen_url': producto.imagenUrl,
      'categoria_id': producto.categoriaId,
      'disponible': producto.disponible,
      'stock': producto.stock,
      'dias_disponibles': producto.diasDisponibles,
    };
  }

  @override
  Future<List<CategoriaModel>> getCategorias() async {
    final filas = await _supabase
        .from('categorias')
        .select('id, nombre, icono, orden')
        .eq('activa', true)
        .order('orden', ascending: true);
    return filas.map(_categoriaDesdeFila).toList();
  }

  @override
  Future<List<ProductoModel>> getProductos() async {
    final filas = await _supabase
        .from('productos')
        .select('id, nombre, descripcion, precio, imagen_url, categoria_id, disponible, stock, dias_disponibles')
        .eq('disponible', true)
        .order('nombre', ascending: true);
    return filas.map(_productoDesdeFila).toList();
  }

  @override
  Future<List<ProductoModel>> getProductosByCategoria(String categoriaId) async {
    final filas = await _supabase
        .from('productos')
        .select('id, nombre, descripcion, precio, imagen_url, categoria_id, disponible, stock, dias_disponibles')
        .eq('disponible', true)
        .eq('categoria_id', categoriaId)
        .order('nombre', ascending: true);
    return filas.map(_productoDesdeFila).toList();
  }

  /// El servidor verifica por RLS que solo el administrador pueda escribir.
  @override
  Future<String> crearProducto(ProductoModel producto) async {
    final fila = await _supabase
        .from('productos')
        .insert(_productoParaGuardar(producto))
        .select('id')
        .single();
    return fila['id'].toString();
  }

  @override
  Future<void> actualizarProducto(ProductoModel producto) async {
    await _supabase
        .from('productos')
        .update(_productoParaGuardar(producto))
        .eq('id', producto.id);
  }

  /// No se borra fisicamente: los productos quedan como no disponibles.
  @override
  Future<void> eliminarProducto(String id) async {
    await _supabase
        .from('productos')
        .update({'disponible': false})
        .eq('id', id);
  }
}

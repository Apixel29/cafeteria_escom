import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/producto_entity.dart';
import '../../domain/repositories/producto_repository.dart';
import '../datasources/local/producto_local_datasource.dart';
import '../datasources/remote/producto_remote_datasource.dart';
import '../models/producto_model.dart';

/// Supabase es la fuente de verdad para productos visibles.
/// Se conserva la cache local para otra etapa, pero nunca se usa como
/// sustituto en un resultado vacio: eso mostraria productos ocultos.
class ProductoRepositoryImpl implements ProductoRepository {
  final ProductoRemoteDataSource _remoteDataSource;
  final ProductoLocalDataSource _localDataSource;

  ProductoRepositoryImpl({
    required ProductoRemoteDataSource remoteDataSource,
    required ProductoLocalDataSource localDataSource,
  })  : _remoteDataSource = remoteDataSource,
        _localDataSource = localDataSource;

  @override
  Future<Either<Failure, List<CategoriaEntity>>> getCategorias() async {
    try {
      final categorias = await _remoteDataSource.getCategorias();
      try {
        await _localDataSource.cacheCategorias(categorias);
      } catch (_) {
        // La cache opcional nunca debe bloquear la lectura del servidor.
      }
      return Right(categorias);
    } catch (e) {
      return Left(ServerFailure(message: 'No se pudieron consultar las categorias: $e'));
    }
  }

  @override
  Future<Either<Failure, List<ProductoEntity>>> getAll() async {
    try {
      final productos = await _remoteDataSource.getProductos();
      try {
        await _localDataSource.cacheProductos(productos);
      } catch (_) {
        // Una cache obsoleta no reemplaza los resultados de Supabase.
      }
      return Right(productos);
    } catch (e) {
      return Left(ServerFailure(message: 'No se pudo consultar el menu: $e'));
    }
  }

  @override
  Future<Either<Failure, List<ProductoEntity>>> getByCategoria(
      String categoriaId) async {
    try {
      final productos =
          await _remoteDataSource.getProductosByCategoria(categoriaId);
      return Right(productos);
    } catch (e) {
      return Left(ServerFailure(message: 'Error al filtrar por categoria: $e'));
    }
  }

  @override
  Future<Either<Failure, List<ProductoEntity>>> buscar(String query) async {
    try {
      // Buscar sobre resultados actuales, nunca sobre el seed de SQLite.
      final productos = await _remoteDataSource.getProductos();
      final texto = query.trim().toLowerCase();
      return Right(productos.where((p) {
        return p.nombre.toLowerCase().contains(texto) ||
            p.descripcion.toLowerCase().contains(texto);
      }).toList());
    } catch (e) {
      return Left(ServerFailure(message: 'No se pudo buscar en el menu: $e'));
    }
  }

  @override
  Future<Either<Failure, String>> crear(ProductoEntity producto) async {
    try {
      final modelo = ProductoModel.fromEntity(producto);
      final id = await _remoteDataSource.crearProducto(modelo);
      return Right(id);
    } catch (e) {
      return Left(ServerFailure(message: 'No se pudo crear el producto: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> actualizar(ProductoEntity producto) async {
    try {
      await _remoteDataSource
          .actualizarProducto(ProductoModel.fromEntity(producto));
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(message: 'No se pudo editar el producto: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> eliminar(String productoId) async {
    try {
      await _remoteDataSource.eliminarProducto(productoId);
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(message: 'No se pudo ocultar el producto: $e'));
    }
  }
}

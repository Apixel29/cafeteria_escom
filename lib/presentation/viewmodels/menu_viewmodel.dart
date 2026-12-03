import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repositories/producto_repository.dart';
import '../../domain/usecases/menu/get_categorias_usecase.dart';
import '../../domain/usecases/menu/get_productos_usecase.dart';
import '../../domain/usecases/menu/search_productos_usecase.dart';
import '../../data/datasources/local/producto_local_datasource.dart';
import '../../data/datasources/remote/producto_remote_datasource.dart';
import '../../data/repositories/producto_repository_impl.dart';
import 'menu_state.dart';

final productoLocalDataSourceProvider = Provider<ProductoLocalDataSource>((ref) {
  return ProductoLocalDataSourceImpl();
});

final productoRemoteDataSourceProvider = Provider<ProductoRemoteDataSource>((ref) {
  return ProductoRemoteDataSourceImpl();
});

final productoRepositoryProvider = Provider<ProductoRepository>((ref) {
  final local = ref.watch(productoLocalDataSourceProvider);
  final remote = ref.watch(productoRemoteDataSourceProvider);
  return ProductoRepositoryImpl(remoteDataSource: remote, localDataSource: local);
});

final getCategoriasUseCaseProvider = Provider<GetCategoriasUseCase>((ref) {
  return GetCategoriasUseCase(ref.watch(productoRepositoryProvider));
});

final getProductosUseCaseProvider = Provider<GetProductosUseCase>((ref) {
  return GetProductosUseCase(ref.watch(productoRepositoryProvider));
});

// Se conserva el provider para las otras capas y pruebas del proyecto.
final searchProductosUseCaseProvider = Provider<SearchProductosUseCase>((ref) {
  return SearchProductosUseCase(ref.watch(productoRepositoryProvider));
});

final menuViewModelProvider =
    StateNotifierProvider<MenuViewModel, MenuState>((ref) {
  return MenuViewModel(
    getCategoriasUseCase: ref.watch(getCategoriasUseCaseProvider),
    getProductosUseCase: ref.watch(getProductosUseCaseProvider),
    searchProductosUseCase: ref.watch(searchProductosUseCaseProvider),
  );
});

class MenuViewModel extends StateNotifier<MenuState> {
  final GetCategoriasUseCase _getCategoriasUseCase;
  final GetProductosUseCase _getProductosUseCase;

  // Parametro conservado para no romper inyeccion y pruebas existentes.
  MenuViewModel({
    required GetCategoriasUseCase getCategoriasUseCase,
    required GetProductosUseCase getProductosUseCase,
    required SearchProductosUseCase searchProductosUseCase,
  })  : _getCategoriasUseCase = getCategoriasUseCase,
        _getProductosUseCase = getProductosUseCase,
        super(const MenuState()) {
    loadMenu();
  }

  Future<void> loadMenu() async {
    state = state.copyWith(isLoading: true, clearError: true);

    final catResult = await _getCategoriasUseCase();
    final prodResult = await _getProductosUseCase();

    catResult.fold(
      (failure) => state = state.copyWith(
        categorias: const [],
        productos: const [],
        isLoading: false,
        errorMessage: failure.message,
      ),
      (categorias) {
        prodResult.fold(
          (failure) => state = state.copyWith(
            categorias: categorias,
            productos: const [],
            isLoading: false,
            errorMessage: failure.message,
          ),
          (productos) => state = state.copyWith(
            categorias: categorias,
            productos: productos,
            isLoading: false,
            clearError: true,
          ),
        );
      },
    );
  }

  void selectCategory(String categoriaId) {
    state = state.copyWith(selectedCategoriaId: categoriaId);
  }

  // El filtrado por texto es local sobre la lista vigente de Supabase,
  // para evitar reemplazar la lista base por un subconjunto obsoleto.
  Future<void> setSearchQuery(String query) async {
    state = state.copyWith(searchQuery: query);
  }

  Future<void> refresh() async {
    await loadMenu();
  }
}

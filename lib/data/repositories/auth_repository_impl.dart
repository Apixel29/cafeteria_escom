import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/remote/auth_remote_datasource.dart';

/// Repositorio de autenticacion conectado al origen remoto de Supabase.
/// La sesion real la administra Supabase, no se generan tokens falsos.
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;
  final AuthLocalDataSource _localDataSource;

  AuthRepositoryImpl({
    required AuthRemoteDataSource remoteDataSource,
    required AuthLocalDataSource localDataSource,
  })  : _remoteDataSource = remoteDataSource,
        _localDataSource = localDataSource;

  @override
  Future<Either<Failure, UserEntity>> login({
    required String email,
    required String password,
  }) async {
    try {
      final user = await _remoteDataSource.login(
        email: email,
        password: password,
      );
      await _localDataSource.saveUser(user);
      return Right(user);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (e) {
      return Left(
        UnexpectedFailure(message: 'Error inesperado al iniciar sesion: $e'),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> register({
    required String nombre,
    required String apellidos,
    required String email,
    required String password,
  }) async {
    try {
      final user = await _remoteDataSource.register(
        nombre: nombre,
        apellidos: apellidos,
        email: email,
        password: password,
      );

      // Con confirmacion por correo activada, el registro no crea sesion.
      // No conservamos un usuario local como si ya estuviera autenticado.
      if (_remoteDataSource.getCurrentUser()?.uid == user.uid) {
        await _localDataSource.saveUser(user);
      } else {
        await _localDataSource.clearAll();
      }
      return Right(user);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (e) {
      return Left(
        UnexpectedFailure(message: 'Error inesperado en el registro: $e'),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> loginWithGoogle() async {
    try {
      final user = await _remoteDataSource.loginWithGoogle();
      await _localDataSource.saveUser(user);
      return Right(user);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (e) {
      return Left(
        UnexpectedFailure(message: 'Error inesperado con Google: $e'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> sendPasswordReset({
    required String email,
  }) async {
    try {
      await _remoteDataSource.sendPasswordReset(email: email);
      return const Right(null);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (e) {
      return Left(
        UnexpectedFailure(message: 'Error al recuperar contrasena: $e'),
      );
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _remoteDataSource.logout();
    } finally {
      await _localDataSource.clearAll();
    }
  }

  @override
  Future<Either<Failure, UserEntity>> updateProfile({
    required String nombre,
    String? avatarUrl,
  }) async {
    try {
      final current = _remoteDataSource.getCurrentUser();
      if (current == null) {
        return const Left(SessionExpiredFailure());
      }
      final updated = await _remoteDataSource.updateProfile(
        uid: current.uid,
        nombre: nombre,
        avatarUrl: avatarUrl,
      );
      await _localDataSource.saveUser(updated);
      return Right(updated);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (e) {
      return Left(
        UnexpectedFailure(message: 'Error al actualizar el perfil: $e'),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity?>> checkAuthStatus() async {
    try {
      // Supabase determina si hay una sesion autentica vigente.
      // Nunca restaurar sesion desde un token simulado antiguo.
      final user = await _remoteDataSource.restoreCurrentUser();
      if (user == null) {
        await _localDataSource.clearAll();
        return const Right(null);
      }
      await _localDataSource.saveUser(user);
      return Right(user);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (e) {
      return Left(
        UnexpectedFailure(message: 'Error al verificar la sesion: $e'),
      );
    }
  }

  @override
  UserEntity? getCurrentUser() => _remoteDataSource.getCurrentUser();

  @override
  Stream<UserEntity?> get authStateChanges =>
      _remoteDataSource.authStateChanges;
}

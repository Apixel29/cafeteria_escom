
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/user_model.dart';
import '../../../core/errors/failures.dart';
import 'supabase_auth_service.dart';

/// Contrato de autenticacion de CafeterIA ESCOM.
abstract class AuthRemoteDataSource {
  Future<UserModel> login({
    required String email,
    required String password,
  });

  Future<UserModel> register({
    required String nombre,
    required String apellidos,
    required String email,
    required String password,
  });

  Future<UserModel> loginWithGoogle();

  Future<void> sendPasswordReset({
    required String email,
  });

  Future<void> logout();

  Future<UserModel> updateProfile({
    required String uid,
    required String nombre,
    String? avatarUrl,
  });

  UserModel? getCurrentUser();

  Stream<UserModel?> get authStateChanges;

  /// Carga el perfil y rol actuales de forma asincrona.
  /// Conserva compatibilidad con mocks anteriores.
  Future<UserModel?> restoreCurrentUser() async =>
      getCurrentUser();
}

/// Autenticacion con Supabase Auth,
/// public.profiles y public.user_roles.
///
/// Los roles se consultan desde Supabase.
/// Nunca se asignan permisos de administrador
/// basandose en el correo electronico.
class AuthRemoteDataSourceImpl
    implements AuthRemoteDataSource {

  final SupabaseClient _client =
      Supabase.instance.client;

  final SupabaseAuthService _service =
      SupabaseAuthService();

  UserModel? _cachedUser;

  // -----------------------------------------
  // INICIAR SESION CON CORREO Y CONTRASENA
  // -----------------------------------------

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    try {
      final result = await _service.iniciarSesion(
        email: email,
        password: password,
      );

      final user = result.user;

      if (user == null || result.session == null) {
        throw const AuthFailure(
          message:
              'No se pudo abrir la sesion. Verifica tu correo.',
        );
      }

      return await _loadUser(user);

    } on AuthException catch (e) {
      throw AuthFailure(message: e.message);

    } on Failure {
      rethrow;

    } catch (e) {
      throw ServerFailure(
        message: 'Error al iniciar sesion: $e',
      );
    }
  }

  // -----------------------------------------
  // REGISTRAR USUARIO CON SUPABASE
  // -----------------------------------------

  @override
  Future<UserModel> register({
    required String nombre,
    required String apellidos,
    required String email,
    required String password,
  }) async {
    try {
      final result = await _service.registrarUsuario(
        nombre: nombre,
        apellidos: apellidos,
        email: email,
        password: password,
      );

      final user = result.user;

      if (user == null) {
        throw const AuthFailure(
          message: 'No se pudo registrar la cuenta.',
        );
      }

      // Si se necesita confirmar el correo,
      // Supabase no crea una sesion todavia.
      if (result.session != null) {
        return await _loadUser(user);
      }

      return UserModel(
        uid: user.id,
        nombre: nombre.trim(),
        apellidos: apellidos.trim(),
        email: email.trim().toLowerCase(),
        avatarUrl: '',
        rol: 'cliente',
        creadoEn:
            DateTime.tryParse(user.createdAt) ??
            DateTime.now(),
      );

    } on AuthException catch (e) {
      throw AuthFailure(message: e.message);

    } on ArgumentError catch (e) {
      throw AuthFailure(
        message:
            e.message?.toString() ??
            'Datos invalidos.',
      );

    } on Failure {
      rethrow;

    } catch (e) {
      throw ServerFailure(
        message: 'Error al registrar la cuenta: $e',
      );
    }
  }

  // -----------------------------------------
  // INICIAR SESION CON GOOGLE OAUTH
  // -----------------------------------------

  @override
  Future<UserModel> loginWithGoogle() async {
    try {
      // Escuchar el evento antes de abrir Google
      // para no perder la respuesta de Supabase.
      final inicioSesion = _client
          .auth
          .onAuthStateChange
          .firstWhere(
            (evento) =>
                evento.event ==
                    AuthChangeEvent.signedIn &&
                evento.session != null,
          )
          .timeout(
            const Duration(minutes: 2),
          );

      // Abrir el navegador para iniciar sesion.
      final abierto =
          await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo:
            'com.escom.cafeteriaescom://google-callback/',
      );

      if (!abierto) {
        throw const AuthFailure(
          message:
              'No se pudo abrir el inicio de sesion con Google.',
        );
      }

      // Esperar a que Supabase confirme la sesion.
      final evento = await inicioSesion;

      // Consultar el perfil y el rol de Supabase.
      // No otorgar permisos por el correo.
      return await _loadUser(
        evento.session!.user,
      );

    } on TimeoutException {
      throw const AuthFailure(
        message:
            'No se completo el inicio de sesion con Google. '
            'Intentalo nuevamente.',
      );

    } on AuthException catch (e) {
      throw AuthFailure(
        message: e.message,
      );

    } on Failure {
      rethrow;

    } catch (e) {
      throw ServerFailure(
        message:
            'Error al iniciar sesion con Google: $e',
      );
    }
  }

  // -----------------------------------------
  // RECUPERAR CONTRASENA
  // -----------------------------------------

  @override
  Future<void> sendPasswordReset({
    required String email,
  }) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        redirectTo:
            'com.escom.cafeteriaescom://reset-password/',
      );

    } on AuthException catch (e) {
      throw AuthFailure(
        message: e.message,
      );

    } catch (e) {
      throw ServerFailure(
        message:
            'No se pudo solicitar la recuperacion: $e',
      );
    }
  }

  // -----------------------------------------
  // CERRAR SESION
  // -----------------------------------------

  @override
  Future<void> logout() async {
    await _service.cerrarSesion();
    _cachedUser = null;
  }

  // -----------------------------------------
  // ACTUALIZAR PERFIL
  // -----------------------------------------

  @override
  Future<UserModel> updateProfile({
    required String uid,
    required String nombre,
    String? avatarUrl,
  }) async {
    if (_client.auth.currentSession == null ||
        _client.auth.currentUser?.id != uid) {
      throw const SessionExpiredFailure();
    }

    if (nombre.trim().length < 2) {
      throw const AuthFailure(
        message: 'Ingresa un nombre valido.',
      );
    }

    try {
      await _client
          .from('profiles')
          .update({
            'nombre': nombre.trim(),
            if (avatarUrl != null)
              'avatar_url': avatarUrl,
          })
          .eq('id', uid);

      return await _loadUser(
        _client.auth.currentUser!,
      );

    } on AuthException catch (e) {
      throw AuthFailure(
        message: e.message,
      );

    } catch (e) {
      throw ServerFailure(
        message:
            'No se pudo actualizar el perfil: $e',
      );
    }
  }

  // -----------------------------------------
  // OBTENER USUARIO ACTUAL
  // -----------------------------------------

  @override
  UserModel? getCurrentUser() {
    if (_client.auth.currentSession == null) {
      return null;
    }

    final user = _client.auth.currentUser;

    if (user == null) {
      return null;
    }

    if (_cachedUser?.uid == user.id) {
      return _cachedUser;
    }

    return _fromMetadata(user);
  }

  // -----------------------------------------
  // RESTAURAR SESION
  // -----------------------------------------

  @override
  Future<UserModel?> restoreCurrentUser() async {
    if (_client.auth.currentSession == null) {
      _cachedUser = null;
      return null;
    }

    final user = _client.auth.currentUser;

    if (user == null) {
      return null;
    }

    return _loadUser(user);
  }

  // -----------------------------------------
  // ESCUCHAR CAMBIOS DE AUTENTICACION
  // -----------------------------------------

  @override
  Stream<UserModel?> get authStateChanges =>
      _client.auth.onAuthStateChange.map(
        (change) {
          final user = change.session?.user;

          if (user == null) {
            _cachedUser = null;
            return null;
          }

          if (_cachedUser?.uid == user.id) {
            return _cachedUser;
          }

          return _fromMetadata(user);
        },
      );

  // -----------------------------------------
  // OBTENER DATOS DESDE METADATA
  // -----------------------------------------

  UserModel _fromMetadata(User user) {
    final metadata =
        user.userMetadata ?? <String, dynamic>{};

    return UserModel(
      uid: user.id,
      nombre: (
        metadata['nombre'] ??
        metadata['given_name'] ??
        ''
      ).toString(),
      apellidos: (
        metadata['apellidos'] ??
        metadata['family_name'] ??
        ''
      ).toString(),
      email: user.email ?? '',
      avatarUrl:
          (metadata['avatar_url'] ?? '').toString(),
      rol: 'cliente',
      creadoEn:
          DateTime.tryParse(user.createdAt) ??
          DateTime.now(),
    );
  }

  // -----------------------------------------
  // CARGAR PERFIL Y ROL REAL DE SUPABASE
  // -----------------------------------------

  Future<UserModel> _loadUser(User user) async {
    final profile = await _client
        .from('profiles')
        .select(
          'nombre, apellidos, avatar_url, created_at',
        )
        .eq('id', user.id)
        .maybeSingle();

    final role = await _client
        .from('user_roles')
        .select('rol')
        .eq('user_id', user.id)
        .maybeSingle();

    final fallback = _fromMetadata(user);

    final model = UserModel(
      uid: user.id,
      nombre:
          (profile?['nombre'] ?? fallback.nombre)
              .toString(),
      apellidos:
          (profile?['apellidos'] ?? fallback.apellidos)
              .toString(),
      email: user.email ?? '',
      avatarUrl:
          (profile?['avatar_url'] ?? fallback.avatarUrl)
              .toString(),
      rol: (role?['rol'] ?? 'cliente').toString(),
      creadoEn:
          DateTime.tryParse(
            (
              profile?['created_at'] ??
              user.createdAt
            ).toString(),
          ) ??
          DateTime.now(),
    );

    _cachedUser = model;

    return model;
  }
}
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/user_model.dart';
import '../../../core/errors/failures.dart';
import 'supabase_auth_service.dart';

/// Contrato de autenticacion de CafeterIA ESCOM.
abstract class AuthRemoteDataSource {
  Future<UserModel> login({required String email, required String password});

  Future<UserModel> register({
    required String nombre,
    required String apellidos,
    required String email,
    required String password,
  });

  Future<UserModel> loginWithGoogle();
  Future<void> sendPasswordReset({required String email});
  Future<void> logout();
  Future<UserModel> updateProfile({
    required String uid,
    required String nombre,
    String? avatarUrl,
  });
  UserModel? getCurrentUser();
  Stream<UserModel?> get authStateChanges;

  /// Carga el perfil y rol actuales de forma asincrona.
  /// La implementacion base conserva compatibilidad con mocks anteriores.
  Future<UserModel?> restoreCurrentUser() async => getCurrentUser();
}

/// Implementacion REAL de Supabase Auth + public.profiles + public.user_roles.
/// Nunca determina roles por contenido de correos electronicos.
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final SupabaseClient _client = Supabase.instance.client;
  final SupabaseAuthService _service = SupabaseAuthService();
  UserModel? _cachedUser;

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
          message: 'No se pudo abrir la sesion. Verifica tu correo.',
        );
      }
      return await _loadUser(user);
    } on AuthException catch (e) {
      throw AuthFailure(message: e.message);
    } on Failure {
      rethrow;
    } catch (e) {
      throw ServerFailure(message: 'Error al iniciar sesion: $e');
    }
  }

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
        throw const AuthFailure(message: 'No se pudo registrar la cuenta.');
      }
      // Con Confirm email activado, result.session es null.
      // NO creamos una sesion local ni damos acceso al menu.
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
        creadoEn: DateTime.tryParse(user.createdAt) ?? DateTime.now(),
      );
    } on AuthException catch (e) {
      throw AuthFailure(message: e.message);
    } on ArgumentError catch (e) {
      throw AuthFailure(message: e.message?.toString() ?? 'Datos invalidos.');
    } on Failure {
      rethrow;
    } catch (e) {
      throw ServerFailure(message: 'Error al registrar la cuenta: $e');
    }
  }

  @override
  Future<UserModel> loginWithGoogle() async {
    // Desactivado hasta configurar OAuth de Google real en Supabase.
    // Ya NO devolvemos la identidad ficticia Comunidad Politecnica.
    throw const AuthFailure(
      message:
          'El inicio de sesion con Google aun no esta configurado. '
          'Usa tu correo y contrasena por ahora.',
    );
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        redirectTo: 'com.escom.cafeteriaescom://reset-password/',
      );
    } on AuthException catch (e) {
      throw AuthFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'No se pudo solicitar la recuperación: $e');
    }
  }

  @override
  Future<void> logout() async {
    await _service.cerrarSesion();
    _cachedUser = null;
  }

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
      throw const AuthFailure(message: 'Ingresa un nombre valido.');
    }
    try {
      await _client
          .from('profiles')
          .update({
            'nombre': nombre.trim(),
            if (avatarUrl != null) 'avatar_url': avatarUrl,
          })
          .eq('id', uid);
      return await _loadUser(_client.auth.currentUser!);
    } on AuthException catch (e) {
      throw AuthFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'No se pudo actualizar el perfil: $e');
    }
  }

  @override
  UserModel? getCurrentUser() {
    if (_client.auth.currentSession == null) return null;
    final user = _client.auth.currentUser;
    if (user == null) return null;
    if (_cachedUser?.uid == user.id) return _cachedUser;
    return _fromMetadata(user);
  }

  @override
  Future<UserModel?> restoreCurrentUser() async {
    if (_client.auth.currentSession == null) {
      _cachedUser = null;
      return null;
    }
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return _loadUser(user);
  }

  @override
  Stream<UserModel?> get authStateChanges =>
      _client.auth.onAuthStateChange.map((change) {
        final user = change.session?.user;
        if (user == null) {
          _cachedUser = null;
          return null;
        }
        return _cachedUser?.uid == user.id ? _cachedUser : _fromMetadata(user);
      });

  UserModel _fromMetadata(User user) {
    final metadata = user.userMetadata ?? <String, dynamic>{};
    return UserModel(
      uid: user.id,
      nombre: (metadata['nombre'] ?? metadata['given_name'] ?? '').toString(),
      apellidos: (metadata['apellidos'] ?? metadata['family_name'] ?? '')
          .toString(),
      email: user.email ?? '',
      avatarUrl: (metadata['avatar_url'] ?? '').toString(),
      rol: 'cliente', // Rol provisional hasta consultar user_roles.
      creadoEn: DateTime.tryParse(user.createdAt) ?? DateTime.now(),
    );
  }

  Future<UserModel> _loadUser(User user) async {
    // La tabla profiles fue creada con RLS para el propio usuario.
    final profile = await _client
        .from('profiles')
        .select('nombre, apellidos, avatar_url, created_at')
        .eq('id', user.id)
        .maybeSingle();
    // Los roles solo pueden consultarse, no alterarse desde la app.
    final role = await _client
        .from('user_roles')
        .select('rol')
        .eq('user_id', user.id)
        .maybeSingle();

    final fallback = _fromMetadata(user);
    final model = UserModel(
      uid: user.id,
      nombre: (profile?['nombre'] ?? fallback.nombre).toString(),
      apellidos: (profile?['apellidos'] ?? fallback.apellidos).toString(),
      email: user.email ?? '',
      avatarUrl: (profile?['avatar_url'] ?? fallback.avatarUrl).toString(),
      rol: (role?['rol'] ?? 'cliente').toString(),
      creadoEn:
          DateTime.tryParse(
            (profile?['created_at'] ?? user.createdAt).toString(),
          ) ??
          DateTime.now(),
    );
    _cachedUser = model;
    return model;
  }
}

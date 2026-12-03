
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // Registrar un estudiante con datos reales
  Future<AuthResponse> registrarUsuario({
    required String nombre,
    required String apellidos,
    required String email,
    required String password,
  }) async {
    final nombreLimpio = nombre.trim();
    final apellidosLimpios = apellidos.trim();

    if (nombreLimpio.length < 2 ||
        apellidosLimpios.length < 2) {
      throw ArgumentError(
        'Debes ingresar tu nombre y al menos un apellido.',
      );
    }

    return await _supabase.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      emailRedirectTo:
      'com.escom.cafeteriaescom://login-callback/',
      data: {
        'nombre': nombreLimpio,
        'apellidos': apellidosLimpios,
      },
    );
  }

  // Iniciar sesion con correo y contraseña
  Future<AuthResponse> iniciarSesion({
    required String email,
    required String password,
  }) async {
    return await _supabase.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
  }

  // Obtener al usuario autenticado
  User? get usuarioActual => _supabase.auth.currentUser;

  // Cerrar la sesion
  Future<void> cerrarSesion() async {
    await _supabase.auth.signOut();
  }
}

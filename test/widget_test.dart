
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:cafeteria_escom/app.dart';
import 'package:cafeteria_escom/presentation/views/splash/splash_screen.dart';
import 'package:cafeteria_escom/presentation/views/auth/login_screen.dart';

// Almacenamiento temporal exclusivo para las pruebas.
class TestAuthStorage extends GotrueAsyncStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> getItem({required String key}) async {
    return _data[key];
  }

  @override
  Future<void> setItem({
    required String key,
    required String value,
  }) async {
    _data[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _data.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Supabase.initialize(
      url: 'https://example.invalid',
      publishableKey: 'test-publishable-key',
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        persistSession: false,
        pkceAsyncStorage: TestAuthStorage(),
      ),
    );
  });

  tearDownAll(() async {
    await Supabase.instance.dispose();
  });

  testWidgets(
    'CafeteriaApp initializes smoke test',
    (WidgetTester tester) async {
      FlutterSecureStorage.setMockInitialValues({});

      final messenger = TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger;

      // Simular los enlaces de Android sin utilizar un dispositivo real.
      messenger.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.app_links/messages'),
        (_) async => null,
      );

      messenger.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.app_links/events'),
        (_) async => null,
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: CafeteriaApp(),
        ),
      );

      // Comprobar que la aplicación y el SplashScreen se muestran.
      expect(find.byType(CafeteriaApp), findsOneWidget);
      expect(find.byType(SplashScreen), findsOneWidget);

      // Esperar la animación y la verificación de sesión.
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();

      // Sin una sesión activa, debe mostrar el inicio de sesión.
      expect(find.byType(CafeteriaApp), findsOneWidget);
      expect(find.byType(LoginScreen), findsOneWidget);

      // Liberar los recursos de la interfaz.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
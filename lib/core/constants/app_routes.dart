import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../presentation/views/splash/splash_screen.dart';
import '../../presentation/views/auth/login_screen.dart';
import '../../presentation/views/auth/register_screen.dart';
import '../../presentation/views/auth/forgot_password_screen.dart';
import '../../presentation/views/auth/reset_password_screen.dart';
import '../../presentation/views/auth/email_confirmed_screen.dart';
import '../../presentation/views/home/access_home_screen.dart';
import '../../presentation/views/profile/personal_profile_editor.dart';
import '../../presentation/views/profile/profile_screen.dart';
import '../../presentation/views/auth/accept_invitation_screen.dart';

class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String emailConfirmed = '/email-confirmed';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String activateAccount = '/activate-account';
  static const String acceptInvitation = '/accept-invitation';
  static const String home = '/home';
  static const String menu = '/menu';
  static const String categoryDetail = '/menu/:categoriaId';
  static const String productDetail = '/product/:id';
  static const String cart = '/cart';
  static const String checkout = '/checkout';
  static const String payment = '/payment';
  static const String orderSuccess = '/order-success';
  static const String orders = '/orders';
  static const String orderDetail = '/orders/:id';
  static const String profile = '/profile';
  static const String editProfile = '/profile/edit';
  static const String admin = '/admin';
  static const String adminMenu = '/admin/menu';
  static const String adminMenuProduct = '/admin/menu/product';
  static const String adminOrders = '/admin/orders';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: true,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.emailConfirmed,
        builder: (context, state) => const EmailConfirmedScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        redirect: (context, state) {
          final desdeRecuperacion = state.extra == true;
          final tieneSesion =
              Supabase.instance.client.auth.currentSession != null;

          if (!desdeRecuperacion || !tieneSesion) {
            return AppRoutes.forgotPassword;
          }

          return null;
        },
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.activateAccount,
        redirect: (context, state) {
          final usuarioId = state.extra;
          final sesion = Supabase.instance.client.auth.currentSession;

          if (usuarioId is! String ||
              sesion == null ||
              sesion.user.id != usuarioId) {
            return AppRoutes.login;
          }

          return null;
        },
        builder: (context, state) => ResetPasswordScreen(
          usuarioInvitadoId: state.extra as String,
        ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        redirect: (context, state) =>
            Supabase.instance.client.auth.currentUser == null
                ? AppRoutes.login
                : null,
        builder: (context, state) => Scaffold(
            appBar: AppBar(title: const Text('Mi perfil')),
            body: const ProfileScreen()),
      ),
      GoRoute(
        path: AppRoutes.editProfile,
        redirect: (context, state) =>
            Supabase.instance.client.auth.currentUser == null
                ? AppRoutes.login
                : null,
        builder: (context, state) => const PersonalProfileEditor(),
      ),
      GoRoute(
        path: AppRoutes.acceptInvitation,
        builder: (context, state) => const AcceptInvitationScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const AccessHomeScreen(),
        routes: [
          GoRoute(
            path: 'menu',
            builder: (context, state) => const Placeholder(),
          ),
          GoRoute(
            path: 'cart',
            builder: (context, state) => const Placeholder(),
          ),
          GoRoute(
            path: 'orders',
            builder: (context, state) => const Placeholder(),
          ),
          GoRoute(
            path: 'profile',
            builder: (context, state) => const Placeholder(),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Ruta no encontrada: ${state.error}'),
      ),
    ),
  );
});

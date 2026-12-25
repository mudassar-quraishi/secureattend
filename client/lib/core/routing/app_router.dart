import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/enrollment/presentation/enrollment_screen.dart';
import '../../features/scan/presentation/scan_screen.dart';
import '../../features/session/presentation/create_session_screen.dart';
import '../../features/session/presentation/session_dashboard_screen.dart';
import '../../features/display_mode/presentation/display_mode_screen.dart';
import '../../features/review/presentation/review_queue_screen.dart';
import '../../features/admin/presentation/admin_dashboard_screen.dart';
import '../../features/auth/providers/auth_provider.dart';

String defaultHomeForRole(String? role) {
  switch (role) {
    case 'STUDENT':
      return '/student/scan';
    case 'FACULTY':
      return '/faculty/sessions';
    case 'ADMIN':
      return '/admin';
    default:
      return '/login';
  }
}

class _AuthRouterRefresh extends ChangeNotifier {
  _AuthRouterRefresh(Ref ref) {
    ref.listen<AuthState>(authStateProvider, (prev, next) {
      if (prev?.isLoggedIn != next.isLoggedIn ||
          prev?.role != next.role ||
          prev?.isInitialized != next.isInitialized) {
        notifyListeners();
      }
    });
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRouterRefresh(ref);
  ref.onDispose(refreshNotifier.dispose);

  String? pendingBootRoute;

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final location = state.matchedLocation;
      final isAuthRoute = location == '/login' ||
          location == '/register' ||
          location == '/forgot-password' ||
          location == '/reset-password';

      if (!authState.isLoggedIn) {
        // Preserve deep links requested while stored auth state is still loading on boot.
        if (!authState.isInitialized && !isAuthRoute && location != '/') {
          pendingBootRoute ??= state.uri.toString();
        } else if (authState.isInitialized) {
          pendingBootRoute = null;
        }
        return isAuthRoute ? null : '/login';
      }

      if (pendingBootRoute != null) {
        final target = pendingBootRoute!;
        pendingBootRoute = null;
        if (target != location) {
          return target;
        }
      }

      if (isAuthRoute || location == '/') {
        return defaultHomeForRole(authState.role);
      }
      return null;
    },
    errorBuilder: (context, state) => const LoginScreen(),
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => '/login',
      ),
      // ---- Auth ----
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => ResetPasswordScreen(
          token: state.uri.queryParameters['token'],
        ),
      ),

      // ---- Student ----
      GoRoute(
        path: '/student/enrollment',
        builder: (context, state) => const EnrollmentScreen(),
      ),
      GoRoute(
        path: '/student/scan',
        builder: (context, state) => const ScanScreen(),
      ),

      // ---- Faculty ----
      GoRoute(
        path: '/faculty/sessions',
        builder: (context, state) => SessionDashboardScreen(
          initialTab: state.uri.queryParameters['tab'],
        ),
      ),
      GoRoute(
        path: '/faculty/sessions/create',
        builder: (context, state) => const CreateSessionScreen(),
      ),
      GoRoute(
        path: '/faculty/display/:sessionId',
        builder: (context, state) => DisplayModeScreen(
          sessionId: state.pathParameters['sessionId']!,
        ),
      ),
      GoRoute(
        path: '/faculty/review',
        builder: (context, state) => const ReviewQueueScreen(),
      ),

      // ---- Admin ----
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminDashboardScreen(),
      ),
    ],
  );
});

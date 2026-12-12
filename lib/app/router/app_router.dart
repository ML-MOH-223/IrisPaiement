import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/features/auth/presentation/account_disabled_screen.dart';
import 'package:scolapay/features/auth/presentation/admin_web_only_screen.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/auth/presentation/force_change_password_screen.dart';
import 'package:scolapay/features/auth/presentation/login_screen.dart';
import 'package:scolapay/features/auth/presentation/mobile_onboarding_screen.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_dashboard_screen.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_shell.dart';
import 'package:scolapay/features/dashboard/presentation/student/student_dashboard_screen.dart';
import 'package:scolapay/features/dashboard/presentation/student/student_shell.dart';
import 'package:scolapay/features/installments/presentation/admin_installments_screen.dart';
import 'package:scolapay/features/installments/presentation/student_installments_screen.dart';
import 'package:scolapay/features/notifications/presentation/notifications_screen.dart';
import 'package:scolapay/features/payments/presentation/admin_payments_screen.dart';
import 'package:scolapay/features/payments/presentation/student_payments_screen.dart';
import 'package:scolapay/features/receipts/presentation/student_receipts_screen.dart';
import 'package:scolapay/features/students/presentation/admin_student_detail_screen.dart';
import 'package:scolapay/features/students/presentation/admin_students_screen.dart';
import 'package:scolapay/features/students/presentation/admin_users_screen.dart';
import 'package:scolapay/features/students/presentation/student_profile_screen.dart';
import 'package:scolapay/features/tuition/presentation/student_tuition_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((Ref ref) {
  final _RouterRefreshNotifier refreshNotifier = _RouterRefreshNotifier();
  final bool isAdminAllowed = ref.watch(isAdminPlatformAllowedProvider);

  ref.listen<AuthGateStatus>(authGateStatusProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.listen<bool>(mobileOnboardingCompletedProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.onDispose(refreshNotifier.dispose);

  final GoRouter router = GoRouter(
    initialLocation: isAdminAllowed ? '/login' : '/onboarding',
    refreshListenable: refreshNotifier,
    redirect: (BuildContext context, GoRouterState state) {
      final AuthGateStatus status = ref.read(authGateStatusProvider);
      final bool onboardingDone = ref.read(mobileOnboardingCompletedProvider);
      final String loc = state.matchedLocation;

      switch (status) {
        case AuthGateStatus.loading:
          return loc == '/splash' ? null : '/splash';
        case AuthGateStatus.unauthenticated:
          if (!isAdminAllowed && !onboardingDone) {
            return loc == '/onboarding' ? null : '/onboarding';
          }
          return loc == '/login' ? null : '/login';
        case AuthGateStatus.accountDisabledOrMissing:
          return loc == '/account-disabled' ? null : '/account-disabled';
        case AuthGateStatus.adminWebOnlyBlocked:
          return loc == '/admin-web-only' ? null : '/admin-web-only';
        case AuthGateStatus.authenticatedAdmin:
          if (!isAdminAllowed) {
            return loc == '/admin-web-only' ? null : '/admin-web-only';
          }
          if (!loc.startsWith('/admin')) {
            return '/admin';
          }
          return null;
        case AuthGateStatus.studentMustChangePassword:
          return loc == '/force-change-password'
              ? null
              : '/force-change-password';
        case AuthGateStatus.authenticatedStudent:
          if (!loc.startsWith('/student')) {
            return '/student';
          }
          return null;
      }
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/splash',
        builder: (_, _) => const AuthSplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const MobileOnboardingScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/account-disabled',
        builder: (_, _) => const AccountDisabledScreen(),
      ),
      GoRoute(
        path: '/admin-web-only',
        builder: (_, _) => const AdminWebOnlyScreen(),
      ),
      GoRoute(
        path: '/force-change-password',
        builder: (_, _) => const ForceChangePasswordScreen(),
      ),

      // Espace Administration (accessible uniquement sur navigateur Web)
      if (isAdminAllowed)
        StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) {
          return AdminShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/admin',
                builder: (_, _) => const AdminDashboardScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'notifications',
                    builder: (_, _) => const NotificationsScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/admin/students',
                builder: (_, _) => const AdminStudentsScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':studentId',
                    builder: (BuildContext context, GoRouterState state) {
                      final String studentId =
                          state.pathParameters['studentId'] ?? '';
                      return AdminStudentDetailScreen(studentId: studentId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/admin/payments',
                builder: (_, _) => const AdminPaymentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/admin/installments',
                builder: (_, _) => const AdminInstallmentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/admin/users',
                builder: (_, _) => const AdminUsersScreen(),
              ),
            ],
          ),
        ],
      ),

      // Espace Étudiant
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) {
          return StudentShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/student',
                builder: (_, _) => const StudentDashboardScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'profile',
                    builder: (_, _) => const StudentProfileScreen(),
                  ),
                  GoRoute(
                    path: 'notifications',
                    builder: (_, _) => const NotificationsScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/student/tuition',
                builder: (_, _) => const StudentTuitionScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/student/installments',
                builder: (_, _) => const StudentInstallmentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/student/payments',
                builder: (_, _) => const StudentPaymentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/student/receipts',
                builder: (_, _) => const StudentReceiptsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

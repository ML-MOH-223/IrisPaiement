import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/router/app_router.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';

/// Widget racine de l'application ScolaPay connecté à Riverpod et GoRouter.
class ScolaPayApp extends ConsumerWidget {
  const ScolaPayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter router = ref.watch(appRouterProvider);

    // Synchronise automatiquement le jeton FCM sur mobile lors d'une session active
    // et déconnecte immédiatement tout compte administrateur qui tenterait d'accéder sur mobile.
    ref.listen<AuthGateStatus>(authGateStatusProvider, (_, AuthGateStatus next) {
      final fcm = ref.read(fcmServiceProvider);
      if (next == AuthGateStatus.authenticatedAdmin ||
          next == AuthGateStatus.authenticatedStudent) {
        final String? uid = ref.read(authUidProvider).value;
        if (uid != null) {
          fcm.bindUser(uid);
        }
      } else if (next == AuthGateStatus.adminWebOnlyBlocked) {
        ref
            .read(authNoticeProvider.notifier)
            .setMessage(adminWebOnlyNoticeMessage);
        unawaited(signOutCleanly(ref));
      } else if (next == AuthGateStatus.unauthenticated ||
          next == AuthGateStatus.accountDisabledOrMissing) {
        fcm.unbindUser();
      }
    });

    return MaterialApp.router(
      title: isMobileWebPreview ? 'ScolaPay Mobile (Étudiant)' : 'ScolaPay',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
      locale: const Locale('fr', 'FR'),
      supportedLocales: const <Locale>[
        Locale('fr', 'FR'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (BuildContext context, Widget? child) {
        if (!kIsWeb || !isMobileWebPreview || child == null) {
          return child ?? const SizedBox.shrink();
        }
        final MediaQueryData mq = MediaQuery.of(context);
        if (mq.size.width <= 460) {
          return child;
        }
        final double phoneWidth = 412;
        final double phoneHeight = (mq.size.height - 32).clamp(620.0, 860.0);
        return ColoredBox(
          color: const Color(0xFF0A162E),
          child: Center(
            child: Container(
              width: phoneWidth,
              height: phoneHeight,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(36),
                border: Border.all(
                  color: const Color(0xFF233659),
                  width: 6,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 42,
                    offset: Offset(0, 18),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: MediaQuery(
                data: mq.copyWith(
                  size: Size(phoneWidth - 12, phoneHeight - 12),
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

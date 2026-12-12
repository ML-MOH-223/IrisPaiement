import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/data/firebase_auth_repository.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/domain/auth_repository.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';

/// Déconnexion propre : désenregistre d'abord le jeton FCM tant que `request.auth`
/// est valide, puis ferme la session Firebase Auth.
Future<void> signOutCleanly(WidgetRef ref) async {
  await ref.read(fcmServiceProvider).unbindUserAsync();
  try {
    await ref.read(authRepositoryProvider).signOut();
  } catch (_) {
    // Ignore une erreur transitoire lors de la fermeture de session.
  }
}

/// Message affiché lorsqu'un administrateur tente de se connecter depuis mobile.
const String adminWebOnlyNoticeMessage =
    'L’espace Administration ScolaPay est réservé au navigateur Web. '
    'L’application mobile est dédiée aux étudiants.';

/// Permet d'afficher l'application mobile Étudiant dans un aperçu téléphone sur Web
/// via `--dart-define=MOBILE_PREVIEW=true` (désactivé par défaut).
const bool isMobileWebPreview = bool.fromEnvironment(
  'MOBILE_PREVIEW',
  defaultValue: false,
);

/// Indique si l'espace Administration est autorisé sur la plateforme courante.
///
/// L'interface Administration est strictement accessible sur navigateur Web (`kIsWeb`).
/// Les applications mobiles (Android/iOS) — ainsi que l'aperçu mobile Web —
/// sont réservées aux étudiants.
final Provider<bool> isAdminPlatformAllowedProvider = Provider<bool>(
  (Ref ref) => kIsWeb && !isMobileWebPreview,
);

class MobileOnboardingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void complete() => state = true;
}

/// Indique si l'écran de lancement (icône animée + onboarding mobile) a été vu.
final NotifierProvider<MobileOnboardingNotifier, bool>
mobileOnboardingCompletedProvider =
    NotifierProvider<MobileOnboardingNotifier, bool>(
      MobileOnboardingNotifier.new,
    );

class AuthNoticeNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setMessage(String message) => state = message;

  void clear() => state = null;
}

/// Message persistant affiché sur l'écran de connexion (ex. refus Admin sur mobile).
final NotifierProvider<AuthNoticeNotifier, String?> authNoticeProvider =
    NotifierProvider<AuthNoticeNotifier, String?>(AuthNoticeNotifier.new);

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>(
      (Ref ref) => FirebaseAuthRepository(
        auth: ref.watch(firebaseAuthProvider),
        firestore: ref.watch(firebaseFirestoreProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      ),
    );

final StreamProvider<String?> authUidProvider = StreamProvider<String?>(
  (Ref ref) => ref.watch(authRepositoryProvider).watchAuthUid(),
);

final StreamProvider<AppUser?> currentUserProvider = StreamProvider<AppUser?>(
  (Ref ref) {
    final String? uid = ref.watch(authUidProvider).value;
    if (uid == null) {
      return Stream<AppUser?>.value(null);
    }
    return ref.watch(authRepositoryProvider).watchUserProfile(uid);
  },
);

final StreamProvider<List<AppUser>> allUsersProvider =
    StreamProvider<List<AppUser>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<AppUser>>.value(const <AppUser>[]);
      }
      return ref.watch(authRepositoryProvider).watchAllUsers();
    });

enum AuthGateStatus {
  loading,
  unauthenticated,
  accountDisabledOrMissing,
  adminWebOnlyBlocked,
  authenticatedAdmin,
  studentMustChangePassword,
  authenticatedStudent,
}

final Provider<AuthGateStatus> authGateStatusProvider =
    Provider<AuthGateStatus>((Ref ref) {
      final AsyncValue<String?> authUidAsync = ref.watch(authUidProvider);
      if (authUidAsync.isLoading) {
        return AuthGateStatus.loading;
      }

      final String? uid = authUidAsync.value;
      if (uid == null) {
        return AuthGateStatus.unauthenticated;
      }

      final AsyncValue<AppUser?> userAsync = ref.watch(currentUserProvider);
      if (userAsync.isLoading) {
        return AuthGateStatus.loading;
      }

      final AppUser? user = userAsync.value;
      if (user == null || !user.isActive) {
        return AuthGateStatus.accountDisabledOrMissing;
      }

      if (user.isAdmin) {
        final bool isAdminAllowed = ref.watch(isAdminPlatformAllowedProvider);
        return isAdminAllowed
            ? AuthGateStatus.authenticatedAdmin
            : AuthGateStatus.adminWebOnlyBlocked;
      }

      if (user.mustChangePassword) {
        return AuthGateStatus.studentMustChangePassword;
      }

      return AuthGateStatus.authenticatedStudent;
    });

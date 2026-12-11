import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/installments/data/firestore_installment_repository.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/domain/installment_repository.dart';

final Provider<InstallmentRepository> installmentRepositoryProvider =
    Provider<InstallmentRepository>((Ref ref) {
      return FirestoreInstallmentRepository(
        firestore: ref.watch(firebaseFirestoreProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      );
    });

/// Flux Admin : tous les échéanciers.
final StreamProvider<List<InstallmentPlan>> allInstallmentPlansProvider =
    StreamProvider<List<InstallmentPlan>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<InstallmentPlan>>.value(const <InstallmentPlan>[]);
      }
      return ref.watch(installmentRepositoryProvider).watchAllPlans();
    });

/// Flux Admin : toutes les échéances individuelles.
final StreamProvider<List<InstallmentItem>> allInstallmentsProvider =
    StreamProvider<List<InstallmentItem>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<InstallmentItem>>.value(const <InstallmentItem>[]);
      }
      return ref.watch(installmentRepositoryProvider).watchAllInstallments();
    });

/// Flux Admin : échéanciers d'un étudiant précis.
final studentInstallmentPlansByIdProvider =
    StreamProvider.family<List<InstallmentPlan>, String>(
      (Ref ref, String studentId) {
        return ref
            .watch(installmentRepositoryProvider)
            .watchPlansByStudentId(studentId);
      },
    );

/// Flux Admin : échéances d'un étudiant précis.
final studentInstallmentsByIdProvider =
    StreamProvider.family<List<InstallmentItem>, String>(
      (Ref ref, String studentId) {
        return ref
            .watch(installmentRepositoryProvider)
            .watchInstallmentsByStudentId(studentId);
      },
    );

/// Flux Admin : journal d'audit d'un échéancier.
final installmentPlanHistoryProvider =
    StreamProvider.family<List<InstallmentPlanHistoryEntry>, String>(
      (Ref ref, String planId) {
        return ref
            .watch(installmentRepositoryProvider)
            .watchPlanHistory(planId);
      },
    );

/// Flux Étudiant : ses propres échéanciers (`studentUserId == uid`).
final StreamProvider<List<InstallmentPlan>> currentStudentInstallmentPlansProvider =
    StreamProvider<List<InstallmentPlan>>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<List<InstallmentPlan>>.value(const <InstallmentPlan>[]);
      }
      return ref
          .watch(installmentRepositoryProvider)
          .watchPlansByStudentUserId(uid);
    });

/// Flux Étudiant : ses propres échéances individuelles (`studentUserId == uid`).
final StreamProvider<List<InstallmentItem>> currentStudentInstallmentsProvider =
    StreamProvider<List<InstallmentItem>>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<List<InstallmentItem>>.value(const <InstallmentItem>[]);
      }
      return ref
          .watch(installmentRepositoryProvider)
          .watchInstallmentsByStudentUserId(uid);
    });

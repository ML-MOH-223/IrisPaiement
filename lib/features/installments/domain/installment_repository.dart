import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/students/domain/student.dart';

/// Ligne de saisie pour créer ou modifier une échéance via Cloud Function.
class InstallmentDraft {
  const InstallmentDraft({
    this.id,
    this.label,
    required this.amountCents,
    required this.dueDateKey,
  });

  final String? id;
  final String? label;
  final int amountCents;
  final String dueDateKey;

  Map<String, dynamic> toPayload() => <String, dynamic>{
    'id': ?id,
    'label': ?label,
    'amountCents': amountCents,
    'dueDateKey': dueDateKey,
  };
}

enum InstallmentPlanStatusAction {
  suspend('suspend'),
  resume('resume'),
  close('close');

  const InstallmentPlanStatusAction(this.value);
  final String value;
}

abstract interface class InstallmentRepository {
  Stream<List<InstallmentPlan>> watchAllPlans();
  Stream<List<InstallmentPlan>> watchPlansByStudentId(String studentId);
  Stream<List<InstallmentPlan>> watchPlansByStudentUserId(String studentUserId);

  Stream<List<InstallmentItem>> watchAllInstallments();
  Stream<List<InstallmentItem>> watchInstallmentsByPlanId(String planId);
  Stream<List<InstallmentItem>> watchInstallmentsByStudentId(String studentId);
  Stream<List<InstallmentItem>> watchInstallmentsByStudentUserId(
    String studentUserId,
  );

  Stream<List<InstallmentPlanHistoryEntry>> watchPlanHistory(String planId);

  Future<void> setStudentInstallmentAuthorization({
    required String studentId,
    required InstallmentAuthorizationStatus status,
    required String reason,
  });

  Future<String> createInstallmentPlan({
    required String tuitionFeeId,
    required List<InstallmentDraft> installments,
    String? notes,
    String? reason,
  });

  Future<void> updateInstallmentPlan({
    required String planId,
    required int expectedVersion,
    required String reason,
    required List<InstallmentDraft> installments,
    int? newFeeTotalAmountCents,
    String? notes,
  });

  Future<void> setInstallmentPlanStatus({
    required String planId,
    required InstallmentPlanStatusAction action,
    required String reason,
  });

  Future<int> triggerInstallmentRemindersCheck();
}

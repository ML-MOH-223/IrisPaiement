import 'package:equatable/equatable.dart';

enum TuitionStatus {
  unpaid('Non payé'),
  partial('Partiel'),
  paid('Soldé');

  const TuitionStatus(this.label);
  final String label;
}

/// Entité métier d'un frais de scolarité (`tuition_fees/{feeId}`).
class TuitionFee extends Equatable {
  const TuitionFee({
    required this.id,
    required this.studentId,
    required this.studentUserId,
    required this.label,
    required this.academicYear,
    required this.totalAmountCents,
    required this.paidAmountCents,
    required this.currency,
    required this.dueDate,
    required this.isArchived,
    required this.archivedAt,
    required this.archivedBy,
    required this.archiveReason,
    required this.reactivatedAt,
    required this.reactivatedBy,
    required this.reactivationReason,
    required this.reactivationCount,
    this.activeInstallmentPlanId,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String studentId;
  final String studentUserId;
  final String label;
  final String academicYear;
  final int totalAmountCents;
  final int paidAmountCents;
  final String currency;
  final DateTime dueDate;
  final bool isArchived;
  final DateTime? archivedAt;
  final String? archivedBy;
  final String? archiveReason;
  final DateTime? reactivatedAt;
  final String? reactivatedBy;
  final String? reactivationReason;
  final int reactivationCount;
  final String? activeInstallmentPlanId;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasActiveInstallmentPlan =>
      activeInstallmentPlanId != null && activeInstallmentPlanId!.isNotEmpty;

  /// Solde restant calculé automatiquement en centimes d'euros.
  int get remainingAmountCents {
    final int diff = totalAmountCents - paidAmountCents;
    return diff > 0 ? diff : 0;
  }

  TuitionStatus get status {
    if (paidAmountCents <= 0) {
      return TuitionStatus.unpaid;
    }
    if (paidAmountCents >= totalAmountCents) {
      return TuitionStatus.paid;
    }
    return TuitionStatus.partial;
  }

  double get progress {
    if (totalAmountCents <= 0) {
      return 0;
    }
    return (paidAmountCents / totalAmountCents).clamp(0.0, 1.0);
  }

  bool isOverdueAt(DateTime reference) {
    return !isArchived &&
        remainingAmountCents > 0 &&
        dueDate.isBefore(reference);
  }

  @override
  List<Object?> get props => <Object?>[
    id,
    studentId,
    studentUserId,
    label,
    academicYear,
    totalAmountCents,
    paidAmountCents,
    currency,
    dueDate,
    isArchived,
    archivedAt,
    archivedBy,
    archiveReason,
    reactivatedAt,
    reactivatedBy,
    reactivationReason,
    reactivationCount,
    activeInstallmentPlanId,
    createdBy,
    createdAt,
    updatedAt,
  ];
}

enum LifecycleAction {
  archived('archived', 'Archivé'),
  reactivated('reactivated', 'Réactivé');

  const LifecycleAction(this.value, this.label);
  final String value;
  final String label;

  static LifecycleAction fromValue(String? raw) {
    return raw == 'reactivated'
        ? LifecycleAction.reactivated
        : LifecycleAction.archived;
  }
}

/// Journal d'audit d'archivage / réactivation (`tuition_fees/{feeId}/lifecycle_logs/{logId}`).
class TuitionLifecycleLog extends Equatable {
  const TuitionLifecycleLog({
    required this.id,
    required this.action,
    required this.performedBy,
    required this.performedAt,
    required this.reason,
    required this.previousIsArchived,
    required this.newIsArchived,
  });

  final String id;
  final LifecycleAction action;
  final String performedBy;
  final DateTime performedAt;
  final String reason;
  final bool previousIsArchived;
  final bool newIsArchived;

  @override
  List<Object?> get props => <Object?>[
    id,
    action,
    performedBy,
    performedAt,
    reason,
    previousIsArchived,
    newIsArchived,
  ];
}

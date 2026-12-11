import 'package:equatable/equatable.dart';

/// Statut global d'un échéancier (`installment_plans/{planId}`).
enum InstallmentPlanStatus {
  active('active', 'Actif'),
  suspended('suspended', 'Suspendu'),
  completed('completed', 'Soldé'),
  closed('closed', 'Clôturé');

  const InstallmentPlanStatus(this.value, this.label);
  final String value;
  final String label;

  static InstallmentPlanStatus fromValue(String? raw) {
    for (final InstallmentPlanStatus s in values) {
      if (s.value == raw) {
        return s;
      }
    }
    return InstallmentPlanStatus.active;
  }
}

/// Statut financier persisté d'une échéance individuelle (`installments/{installmentId}`).
enum InstallmentStatus {
  pending('pending', 'En attente'),
  partial('partial', 'Partiel'),
  paid('paid', 'Payée'),
  superseded('superseded', 'Remplacée');

  const InstallmentStatus(this.value, this.label);
  final String value;
  final String label;

  static InstallmentStatus fromValue(String? raw) {
    for (final InstallmentStatus s in values) {
      if (s.value == raw) {
        return s;
      }
    }
    return InstallmentStatus.pending;
  }
}

/// Échéancier rattaché à un frais de scolarité précis (`installment_plans/{planId}`).
class InstallmentPlan extends Equatable {
  const InstallmentPlan({
    required this.id,
    required this.studentId,
    required this.studentUserId,
    required this.tuitionFeeId,
    required this.feeLabel,
    required this.academicYear,
    required this.currency,
    required this.feeTotalAmountCents,
    required this.initialFeePaidAmountCents,
    required this.plannedAmountCents,
    required this.paidAmountCents,
    required this.installmentsCount,
    required this.status,
    required this.version,
    required this.notes,
    required this.suspendedAt,
    required this.suspendedBy,
    required this.suspensionReason,
    required this.closedAt,
    required this.closedBy,
    required this.closeReason,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String studentId;
  final String studentUserId;
  final String tuitionFeeId;
  final String feeLabel;
  final String academicYear;
  final String currency;
  final int feeTotalAmountCents;
  final int initialFeePaidAmountCents;
  final int plannedAmountCents;
  final int paidAmountCents;
  final int installmentsCount;
  final InstallmentPlanStatus status;
  final int version;
  final String? notes;
  final DateTime? suspendedAt;
  final String? suspendedBy;
  final String? suspensionReason;
  final DateTime? closedAt;
  final String? closedBy;
  final String? closeReason;
  final String createdBy;
  final String updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActive => status == InstallmentPlanStatus.active;
  bool get isSuspended => status == InstallmentPlanStatus.suspended;
  bool get isCompleted => status == InstallmentPlanStatus.completed;
  bool get isClosed => status == InstallmentPlanStatus.closed;
  bool get isEditable => isActive || isSuspended;

  int get remainingAmountCents {
    final int diff = plannedAmountCents - paidAmountCents;
    return diff > 0 ? diff : 0;
  }

  double get progress {
    if (plannedAmountCents <= 0) {
      return 0;
    }
    return (paidAmountCents / plannedAmountCents).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props => <Object?>[
    id,
    studentId,
    studentUserId,
    tuitionFeeId,
    feeLabel,
    academicYear,
    currency,
    feeTotalAmountCents,
    initialFeePaidAmountCents,
    plannedAmountCents,
    paidAmountCents,
    installmentsCount,
    status,
    version,
    notes,
    suspendedAt,
    suspendedBy,
    suspensionReason,
    closedAt,
    closedBy,
    closeReason,
    createdBy,
    updatedBy,
    createdAt,
    updatedAt,
  ];
}

/// Détail d'une échéance individuelle (`installments/{installmentId}`).
class InstallmentItem extends Equatable {
  const InstallmentItem({
    required this.id,
    required this.planId,
    required this.studentId,
    required this.studentUserId,
    required this.tuitionFeeId,
    required this.feeLabel,
    required this.planStatus,
    required this.sequenceNumber,
    required this.label,
    required this.amountCents,
    required this.paidAmountCents,
    required this.currency,
    required this.dueDate,
    required this.dueDateKey,
    required this.status,
    required this.paidAt,
    required this.supersededAt,
    required this.supersededByVersion,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String planId;
  final String studentId;
  final String studentUserId;
  final String tuitionFeeId;
  final String feeLabel;
  final InstallmentPlanStatus planStatus;
  final int sequenceNumber;
  final String label;
  final int amountCents;
  final int paidAmountCents;
  final String currency;
  final DateTime dueDate;
  final String dueDateKey;
  final InstallmentStatus status;
  final DateTime? paidAt;
  final DateTime? supersededAt;
  final int? supersededByVersion;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPaid => status == InstallmentStatus.paid;
  bool get isPartial => status == InstallmentStatus.partial;
  bool get isPending => status == InstallmentStatus.pending;
  bool get isSuperseded => status == InstallmentStatus.superseded;
  bool get isPayable =>
      planStatus == InstallmentPlanStatus.active &&
      (isPending || isPartial) &&
      remainingAmountCents > 0;

  int get remainingAmountCents {
    final int diff = amountCents - paidAmountCents;
    return diff > 0 ? diff : 0;
  }

  double get progress {
    if (amountCents <= 0) {
      return 0;
    }
    return (paidAmountCents / amountCents).clamp(0.0, 1.0);
  }

  /// Indique si l'échéance est en retard par rapport à une date calendaire donnée.
  bool isOverdueAt(DateTime reference) {
    if (planStatus != InstallmentPlanStatus.active) {
      return false;
    }
    if (isPaid || isSuperseded || remainingAmountCents <= 0) {
      return false;
    }
    final String todayKey = InstallmentScheduleHelper.toDateKey(reference);
    return todayKey.compareTo(dueDateKey) > 0;
  }

  /// Indique si l'échéance arrive aujourd'hui.
  bool isDueTodayAt(DateTime reference) {
    if (planStatus != InstallmentPlanStatus.active ||
        isPaid ||
        isSuperseded ||
        remainingAmountCents <= 0) {
      return false;
    }
    return InstallmentScheduleHelper.toDateKey(reference) == dueDateKey;
  }

  @override
  List<Object?> get props => <Object?>[
    id,
    planId,
    studentId,
    studentUserId,
    tuitionFeeId,
    feeLabel,
    planStatus,
    sequenceNumber,
    label,
    amountCents,
    paidAmountCents,
    currency,
    dueDate,
    dueDateKey,
    status,
    paidAt,
    supersededAt,
    supersededByVersion,
    createdAt,
    updatedAt,
  ];
}

/// Entrée immuable d'audit d'un échéancier (`installment_plans/{planId}/history/{entryId}`).
class InstallmentPlanHistoryEntry extends Equatable {
  const InstallmentPlanHistoryEntry({
    required this.id,
    required this.action,
    required this.version,
    required this.performedBy,
    required this.performedAt,
    required this.reason,
  });

  final String id;
  final String action;
  final int version;
  final String performedBy;
  final DateTime performedAt;
  final String reason;

  String get actionLabel => switch (action) {
    'created' => 'Création',
    'updated' => 'Modification',
    'suspend' => 'Suspension',
    'resume' => 'Réactivation',
    'close' => 'Clôture',
    _ => action,
  };

  @override
  List<Object?> get props => <Object?>[
    id,
    action,
    version,
    performedBy,
    performedAt,
    reason,
  ];
}

/// Utilitaires métiers purs pour le calcul d'échéanciers en centimes d'euro.
abstract final class InstallmentScheduleHelper {
  /// Formate une date en clé calendaire stricte 'YYYY-MM-DD'.
  static String toDateKey(DateTime date) {
    final String y = date.year.toString().padLeft(4, '0');
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Parse une clé 'YYYY-MM-DD' en DateTime locale à midi.
  static DateTime fromDateKey(String dateKey) {
    final List<String> parts = dateKey.split('-');
    if (parts.length != 3) {
      return DateTime.now();
    }
    return DateTime(
      int.tryParse(parts[0]) ?? DateTime.now().year,
      int.tryParse(parts[1]) ?? 1,
      int.tryParse(parts[2]) ?? 1,
      12,
    );
  }

  /// Formate une clé 'YYYY-MM-DD' en 'JJ/MM/AAAA'.
  static String formatDateKeyFr(String dateKey) {
    final List<String> parts = dateKey.split('-');
    if (parts.length != 3) {
      return dateKey;
    }
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }

  /// Répartit exactement un montant en centimes en `count` parts entières sans perte
  /// d'arrondi (le reliquat de centimes éventuel est ajouté à la dernière échéance).
  static List<int> splitAmountCents(int totalCents, int count) {
    if (count <= 0 || totalCents <= 0) {
      return const <int>[];
    }
    final int base = totalCents ~/ count;
    final int remainder = totalCents - (base * count);
    return List<int>.generate(
      count,
      (int i) => i == count - 1 ? base + remainder : base,
      growable: false,
    );
  }

  /// Ajoute `months` mois à une date en gérant les fins de mois (ex. 31 janv -> 28 févr).
  static DateTime addMonths(DateTime base, int months) {
    final int totalMonths = (base.year * 12) + (base.month - 1) + months;
    final int targetYear = totalMonths ~/ 12;
    final int targetMonth = (totalMonths % 12) + 1;
    final int lastDayOfMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final int day = base.day > lastDayOfMonth ? lastDayOfMonth : base.day;
    return DateTime(targetYear, targetMonth, day, 12);
  }
}

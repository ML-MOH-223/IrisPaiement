import 'package:equatable/equatable.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';

/// Synthèse financière calculée automatiquement en centimes d'euros.
class TuitionBalanceSummary extends Equatable {
  const TuitionBalanceSummary({
    required this.totalAmountCents,
    required this.paidAmountCents,
    required this.remainingAmountCents,
    required this.activeFeesCount,
    required this.overdueFeesCount,
  });

  static const TuitionBalanceSummary empty = TuitionBalanceSummary(
    totalAmountCents: 0,
    paidAmountCents: 0,
    remainingAmountCents: 0,
    activeFeesCount: 0,
    overdueFeesCount: 0,
  );

  final int totalAmountCents;
  final int paidAmountCents;
  final int remainingAmountCents;
  final int activeFeesCount;
  final int overdueFeesCount;

  double get completionRate {
    if (totalAmountCents <= 0) {
      return 0;
    }
    return (paidAmountCents / totalAmountCents).clamp(0.0, 1.0);
  }

  TuitionStatus get overallStatus {
    if (totalAmountCents <= 0 || paidAmountCents <= 0) {
      return TuitionStatus.unpaid;
    }
    if (remainingAmountCents <= 0) {
      return TuitionStatus.paid;
    }
    return TuitionStatus.partial;
  }

  @override
  List<Object?> get props => <Object?>[
    totalAmountCents,
    paidAmountCents,
    remainingAmountCents,
    activeFeesCount,
    overdueFeesCount,
  ];
}

/// Calculateur métier pur (aucune dépendance Firebase) en centimes d'euros.
abstract final class TuitionCalculator {
  /// Calcule le total, le payé et le reste à payer à partir des frais actifs
  /// et (si fournis) des paiements validés correspondants.
  static TuitionBalanceSummary compute({
    required List<TuitionFee> fees,
    List<Payment>? payments,
    DateTime? now,
  }) {
    final DateTime referenceDate = now ?? DateTime.now();
    final List<TuitionFee> activeFees = fees
        .where((TuitionFee f) => !f.isArchived)
        .toList(growable: false);

    if (activeFees.isEmpty) {
      return TuitionBalanceSummary.empty;
    }

    int totalCents = 0;
    int overdueCount = 0;
    final Set<String> activeFeeIds = <String>{};

    for (final TuitionFee fee in activeFees) {
      activeFeeIds.add(fee.id);
      totalCents += fee.totalAmountCents;
      if (fee.isOverdueAt(referenceDate)) {
        overdueCount++;
      }
    }

    final Map<String, int> validatedPaidByFee = <String, int>{};
    if (payments != null) {
      for (final Payment payment in payments) {
        if (payment.status == PaymentStatus.validated &&
            activeFeeIds.contains(payment.tuitionFeeId)) {
          validatedPaidByFee[payment.tuitionFeeId] =
              (validatedPaidByFee[payment.tuitionFeeId] ?? 0) +
              payment.amountCents;
        }
      }
    }

    // Calcule le cumul payé et le reste à payer FRAIS PAR FRAIS afin qu'un
    // surpaiement sur un frais ne masque jamais le solde dû d'un autre frais.
    int paidCents = 0;
    int remainingCents = 0;
    for (final TuitionFee fee in activeFees) {
      final int feePaidCents = payments != null
          ? (validatedPaidByFee[fee.id] ?? 0)
          : fee.paidAmountCents;
      paidCents += feePaidCents;
      final int feeRemaining = fee.totalAmountCents - feePaidCents;
      if (feeRemaining > 0) {
        remainingCents += feeRemaining;
      }
    }

    return TuitionBalanceSummary(
      totalAmountCents: totalCents,
      paidAmountCents: paidCents,
      remainingAmountCents: remainingCents,
      activeFeesCount: activeFees.length,
      overdueFeesCount: overdueCount,
    );
  }
}

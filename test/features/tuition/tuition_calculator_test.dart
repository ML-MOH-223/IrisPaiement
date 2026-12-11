import 'package:flutter_test/flutter_test.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';

void main() {
  final DateTime now = DateTime(2026, 10, 1);

  TuitionFee makeFee({
    required String id,
    required int totalAmountCents,
    required int paidAmountCents,
    bool isArchived = false,
    DateTime? dueDate,
  }) {
    return TuitionFee(
      id: id,
      studentId: 'stu-1',
      studentUserId: 'uid-1',
      label: 'Frais $id',
      academicYear: '2026-2027',
      totalAmountCents: totalAmountCents,
      paidAmountCents: paidAmountCents,
      currency: 'EUR',
      dueDate: dueDate ?? DateTime(2026, 11, 1),
      isArchived: isArchived,
      archivedAt: isArchived ? now : null,
      archivedBy: isArchived ? 'admin-1' : null,
      archiveReason: isArchived ? 'Archivé' : null,
      reactivatedAt: null,
      reactivatedBy: null,
      reactivationReason: null,
      reactivationCount: 0,
      createdBy: 'admin-1',
      createdAt: now,
      updatedAt: now,
    );
  }

  Payment makePayment({
    required String id,
    required String feeId,
    required int amountCents,
    PaymentStatus status = PaymentStatus.validated,
  }) {
    return Payment(
      id: id,
      studentId: 'stu-1',
      studentUserId: 'uid-1',
      tuitionFeeId: feeId,
      amountCents: amountCents,
      currency: 'EUR',
      paidAt: now,
      method: PaymentMethod.bankTransfer,
      reference: 'REF-$id',
      status: status,
      notes: null,
      receiptId: id,
      receiptStatus: status == PaymentStatus.validated
          ? ReceiptStatus.ready
          : ReceiptStatus.voided,
      recordedBy: 'admin-1',
      cancelledAt: status == PaymentStatus.cancelled ? now : null,
      cancelledBy: status == PaymentStatus.cancelled ? 'admin-1' : null,
      cancellationReason: status == PaymentStatus.cancelled ? 'Erreur' : null,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('TuitionCalculator', () {
    test('calcule total, payé, reste et retards en ignorant les frais archivés', () {
      final List<TuitionFee> fees = <TuitionFee>[
        makeFee(
          id: 'f1',
          totalAmountCents: 100000,
          paidAmountCents: 40000,
          dueDate: DateTime(2026, 9, 15), // en retard
        ),
        makeFee(
          id: 'f2',
          totalAmountCents: 50000,
          paidAmountCents: 50000,
          dueDate: DateTime(2026, 9, 10), // soldé -> pas en retard
        ),
        makeFee(
          id: 'f3-archived',
          totalAmountCents: 80000,
          paidAmountCents: 0,
          isArchived: true,
          dueDate: DateTime(2026, 9, 1),
        ),
      ];

      final TuitionBalanceSummary summary = TuitionCalculator.compute(
        fees: fees,
        now: now,
      );

      expect(summary.totalAmountCents, 150000);
      expect(summary.paidAmountCents, 90000);
      expect(summary.remainingAmountCents, 60000);
      expect(summary.activeFeesCount, 2);
      expect(summary.overdueFeesCount, 1);
      expect(summary.overallStatus, TuitionStatus.partial);
    });

    test('ignore les paiements annulés lorsqu’on calcule à partir des paiements', () {
      final List<TuitionFee> fees = <TuitionFee>[
        makeFee(id: 'f1', totalAmountCents: 100000, paidAmountCents: 30000),
      ];
      final List<Payment> payments = <Payment>[
        makePayment(id: 'p1', feeId: 'f1', amountCents: 30000),
        makePayment(
          id: 'p2',
          feeId: 'f1',
          amountCents: 20000,
          status: PaymentStatus.cancelled,
        ),
      ];

      final TuitionBalanceSummary summary = TuitionCalculator.compute(
        fees: fees,
        payments: payments,
        now: now,
      );

      expect(summary.totalAmountCents, 100000);
      expect(summary.paidAmountCents, 30000);
      expect(summary.remainingAmountCents, 70000);
    });

    test(
      'un trop-perçu sur un frais A ne masque jamais le reste à payer d’un frais B',
      () {
        final List<TuitionFee> fees = <TuitionFee>[
          makeFee(id: 'f1', totalAmountCents: 100000, paidAmountCents: 150000),
          makeFee(id: 'f2', totalAmountCents: 100000, paidAmountCents: 0),
        ];

        final TuitionBalanceSummary summary = TuitionCalculator.compute(
          fees: fees,
          now: now,
        );

        expect(summary.totalAmountCents, 200000);
        expect(summary.paidAmountCents, 150000);
        expect(summary.remainingAmountCents, 100000);
        expect(summary.overallStatus, TuitionStatus.partial);
      },
    );
  });
}

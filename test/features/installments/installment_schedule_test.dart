import 'package:flutter_test/flutter_test.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';

void main() {
  test(
    'InstallmentScheduleHelper répartit exactement les centimes sans perte d’arrondi',
    () {
      // 1 000,00 € (100000 cts) en 3 échéances => 33333 + 33333 + 33334 = 100000
      final List<int> parts = InstallmentScheduleHelper.splitAmountCents(
        100000,
        3,
      );
      expect(parts, <int>[33333, 33333, 33334]);
      expect(parts.reduce((int a, int b) => a + b), 100000);
    },
  );

  test(
    'InstallmentItem détecte exactement le retard, le jour J et exclut les échéances payées ou suspendues',
    () {
      final DateTime created = DateTime(2026, 9, 1);
      final InstallmentItem pendingItem = InstallmentItem(
        id: 'inst-1',
        planId: 'plan-1',
        studentId: 'stu-1',
        studentUserId: 'uid-1',
        tuitionFeeId: 'fee-1',
        feeLabel: 'Scolarité 2026-2027',
        planStatus: InstallmentPlanStatus.active,
        sequenceNumber: 1,
        label: 'Échéance 1 / 3',
        amountCents: 50000,
        paidAmountCents: 0,
        currency: 'EUR',
        dueDate: DateTime(2026, 10, 15, 12),
        dueDateKey: '2026-10-15',
        status: InstallmentStatus.pending,
        paidAt: null,
        supersededAt: null,
        supersededByVersion: null,
        createdAt: created,
        updatedAt: created,
      );

      expect(pendingItem.isOverdueAt(DateTime(2026, 10, 14)), isFalse);
      expect(pendingItem.isDueTodayAt(DateTime(2026, 10, 15)), isTrue);
      expect(pendingItem.isOverdueAt(DateTime(2026, 10, 15)), isFalse);
      expect(pendingItem.isOverdueAt(DateTime(2026, 10, 16)), isTrue);

      final InstallmentItem paidItem = InstallmentItem(
        id: 'inst-2',
        planId: 'plan-1',
        studentId: 'stu-1',
        studentUserId: 'uid-1',
        tuitionFeeId: 'fee-1',
        feeLabel: 'Scolarité 2026-2027',
        planStatus: InstallmentPlanStatus.active,
        sequenceNumber: 2,
        label: 'Échéance 2 / 3',
        amountCents: 50000,
        paidAmountCents: 50000,
        currency: 'EUR',
        dueDate: DateTime(2026, 10, 15, 12),
        dueDateKey: '2026-10-15',
        status: InstallmentStatus.paid,
        paidAt: DateTime(2026, 10, 10),
        supersededAt: null,
        supersededByVersion: null,
        createdAt: created,
        updatedAt: created,
      );

      expect(paidItem.isOverdueAt(DateTime(2026, 10, 20)), isFalse);
      expect(paidItem.isPayable, isFalse);
    },
  );
}

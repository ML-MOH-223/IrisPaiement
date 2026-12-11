import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/payments/data/firestore_payment_repository.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';

final Provider<PaymentRepository> paymentRepositoryProvider =
    Provider<PaymentRepository>(
      (Ref ref) => FirestorePaymentRepository(
        firestore: ref.watch(firebaseFirestoreProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      ),
    );

final StreamProvider<List<Payment>> allPaymentsProvider =
    StreamProvider<List<Payment>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<Payment>>.value(const <Payment>[]);
      }
      return ref.watch(paymentRepositoryProvider).watchAllPayments();
    });

final studentPaymentsByIdProvider =
    StreamProvider.family<List<Payment>, String>(
      (Ref ref, String studentId) => ref
          .watch(paymentRepositoryProvider)
          .watchPaymentsByStudentId(studentId),
    );

final StreamProvider<List<Payment>> currentStudentPaymentsProvider =
    StreamProvider<List<Payment>>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<List<Payment>>.value(const <Payment>[]);
      }
      return ref
          .watch(paymentRepositoryProvider)
          .watchPaymentsByStudentUserId(uid);
    });

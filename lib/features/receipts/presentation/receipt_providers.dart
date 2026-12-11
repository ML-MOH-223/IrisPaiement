import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/receipts/data/firestore_receipt_repository.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/domain/receipt_repository.dart';

final Provider<ReceiptRepository> receiptRepositoryProvider =
    Provider<ReceiptRepository>(
      (Ref ref) => FirestoreReceiptRepository(
        firestore: ref.watch(firebaseFirestoreProvider),
        storage: ref.watch(firebaseStorageProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      ),
    );

final StreamProvider<List<Receipt>> allReceiptsProvider =
    StreamProvider<List<Receipt>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<Receipt>>.value(const <Receipt>[]);
      }
      return ref.watch(receiptRepositoryProvider).watchAllReceipts();
    });

final studentReceiptsByIdProvider =
    StreamProvider.family<List<Receipt>, String>(
      (Ref ref, String studentId) => ref
          .watch(receiptRepositoryProvider)
          .watchReceiptsByStudentId(studentId),
    );

final StreamProvider<List<Receipt>> currentStudentReceiptsProvider =
    StreamProvider<List<Receipt>>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<List<Receipt>>.value(const <Receipt>[]);
      }
      return ref
          .watch(receiptRepositoryProvider)
          .watchReceiptsByStudentUserId(uid);
    });

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/tuition/data/firestore_tuition_repository.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/domain/tuition_repository.dart';

final Provider<TuitionRepository> tuitionRepositoryProvider =
    Provider<TuitionRepository>(
      (Ref ref) => FirestoreTuitionRepository(
        firestore: ref.watch(firebaseFirestoreProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      ),
    );

final StreamProvider<List<TuitionFee>> allTuitionFeesProvider =
    StreamProvider<List<TuitionFee>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<TuitionFee>>.value(const <TuitionFee>[]);
      }
      return ref.watch(tuitionRepositoryProvider).watchAllFees();
    });

final studentTuitionFeesByIdProvider =
    StreamProvider.family<List<TuitionFee>, String>(
      (Ref ref, String studentId) =>
          ref.watch(tuitionRepositoryProvider).watchFeesByStudentId(studentId),
    );

final StreamProvider<List<TuitionFee>> currentStudentTuitionFeesProvider =
    StreamProvider<List<TuitionFee>>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<List<TuitionFee>>.value(const <TuitionFee>[]);
      }
      return ref
          .watch(tuitionRepositoryProvider)
          .watchFeesByStudentUserId(uid);
    });

final tuitionLifecycleLogsProvider =
    StreamProvider.family<List<TuitionLifecycleLog>, String>(
      (Ref ref, String feeId) =>
          ref.watch(tuitionRepositoryProvider).watchLifecycleLogs(feeId),
    );

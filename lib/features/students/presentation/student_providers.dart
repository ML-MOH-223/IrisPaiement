import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/students/data/firestore_student_repository.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/domain/student_repository.dart';

final Provider<StudentRepository> studentRepositoryProvider =
    Provider<StudentRepository>(
      (Ref ref) => FirestoreStudentRepository(
        firestore: ref.watch(firebaseFirestoreProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      ),
    );

final StreamProvider<List<Student>> allStudentsProvider =
    StreamProvider<List<Student>>((Ref ref) {
      if (ref.watch(authGateStatusProvider) !=
          AuthGateStatus.authenticatedAdmin) {
        return Stream<List<Student>>.value(const <Student>[]);
      }
      return ref.watch(studentRepositoryProvider).watchAllStudents();
    });

final studentByIdProvider = StreamProvider.family<Student?, String>(
  (Ref ref, String studentId) =>
      ref.watch(studentRepositoryProvider).watchStudentById(studentId),
);

final StreamProvider<Student?> currentStudentProfileProvider =
    StreamProvider<Student?>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<Student?>.value(null);
      }
      return ref.watch(studentRepositoryProvider).watchStudentByUserId(uid);
    });

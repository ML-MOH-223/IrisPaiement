import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/students/data/student_model.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/domain/student_repository.dart';
import 'package:scolapay/firebase_options.dart';

class FirestoreStudentRepository implements StudentRepository {
  FirestoreStudentRepository({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : this._(firestore, functions);

  FirestoreStudentRepository._(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _studentsRef =>
      _firestore.collection(FirestoreCollections.students);

  @override
  Stream<List<Student>> watchAllStudents() {
    return _studentsRef.orderBy('lastName').snapshots().map(
      (QuerySnapshot<Map<String, dynamic>> snap) =>
          snap.docs.map(StudentModel.fromFirestore).toList(growable: false),
    );
  }

  @override
  Stream<Student?> watchStudentById(String studentId) {
    return _studentsRef.doc(studentId).snapshots().map(
      (DocumentSnapshot<Map<String, dynamic>> doc) {
        if (!doc.exists) {
          return null;
        }
        return StudentModel.fromFirestore(doc);
      },
    );
  }

  @override
  Stream<Student?> watchStudentByUserId(String userId) {
    return _studentsRef
        .where('userId', isEqualTo: userId)
        .limit(1)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          if (snap.docs.isEmpty) {
            return null;
          }
          return StudentModel.fromFirestore(snap.docs.first);
        });
  }

  @override
  Future<({String uid, String studentId})> createStudentAccount(
    CreateStudentInput input,
  ) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'createUserAccount',
        );
        final HttpsCallableResult<dynamic> result = await callable.call(
          <String, dynamic>{
            'role': UserRole.student.value,
            'email': input.email.trim(),
            'password': input.password,
            'studentNumber': input.studentNumber.trim(),
            'firstName': input.firstName.trim(),
            'lastName': input.lastName.trim(),
            'academicYear': input.academicYear.trim(),
            'phone': _nullIfBlank(input.phone),
            'program': _nullIfBlank(input.program),
          },
        );
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          result.data as Map<dynamic, dynamic>,
        );
        return (
          uid: data['uid'] as String,
          studentId: data['studentId'] as String,
        );
      }

      // Mode Spark (sans Cloud Functions) : création Auth via FirebaseApp secondaire
      // + écriture atomique users/{uid} et students/{studentId} dans Firestore.
      final String appName =
          'scolapay_student_create_${DateTime.now().microsecondsSinceEpoch}';
      final FirebaseApp secondaryApp = await Firebase.initializeApp(
        name: appName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      try {
        final FirebaseAuth secondaryAuth = FirebaseAuth.instanceFor(
          app: secondaryApp,
        );
        final UserCredential cred = await secondaryAuth
            .createUserWithEmailAndPassword(
              email: input.email.trim(),
              password: input.password,
            );
        final String uid = cred.user!.uid;
        final DocumentReference<Map<String, dynamic>> studentRef =
            _studentsRef.doc();
        final DocumentReference<Map<String, dynamic>> userRef = _firestore
            .collection(FirestoreCollections.users)
            .doc(uid);
        final FieldValue now = FieldValue.serverTimestamp();
        final String fullName =
            '${input.firstName.trim()} ${input.lastName.trim()}'.trim();

        final WriteBatch batch = _firestore.batch();
        batch.set(userRef, <String, dynamic>{
          'email': input.email.trim().toLowerCase(),
          'fullName': fullName,
          'role': UserRole.student.value,
          'studentId': studentRef.id,
          'isActive': true,
          'mustChangePassword': true,
          'fcmTokens': const <String>[],
          'authSyncStatus': 'synced',
          'authSyncError': null,
          'lastAccessChangeAt': null,
          'lastAccessChangeBy': null,
          'lastAccessChangeReason': null,
          'createdAt': now,
          'updatedAt': now,
        });
        batch.set(studentRef, <String, dynamic>{
          'userId': uid,
          'studentNumber': input.studentNumber.trim(),
          'firstName': input.firstName.trim(),
          'lastName': input.lastName.trim(),
          'email': input.email.trim().toLowerCase(),
          'phone': _nullIfBlank(input.phone),
          'program': _nullIfBlank(input.program),
          'academicYear': input.academicYear.trim(),
          'isActive': true,
          'installmentAuthorizationStatus':
              InstallmentAuthorizationStatus.notAuthorized.value,
          'installmentAuthUpdatedAt': null,
          'installmentAuthUpdatedBy': null,
          'installmentAuthReason': null,
          'createdAt': now,
          'updatedAt': now,
        });
        await batch.commit();
        await secondaryAuth.signOut();
        return (uid: uid, studentId: studentRef.id);
      } finally {
        await secondaryApp.delete();
      }
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> updateStudentProfile(UpdateStudentInput input) async {
    try {
      await _studentsRef.doc(input.studentId).update(<String, dynamic>{
        'studentNumber': input.studentNumber.trim(),
        'firstName': input.firstName.trim(),
        'lastName': input.lastName.trim(),
        'phone': _nullIfBlank(input.phone),
        'program': _nullIfBlank(input.program),
        'academicYear': input.academicYear.trim(),
        'isActive': input.isActive,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  static String? _nullIfBlank(String? value) {
    final String trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}

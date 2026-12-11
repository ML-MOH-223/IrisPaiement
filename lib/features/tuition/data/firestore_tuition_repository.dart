import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/features/tuition/data/tuition_fee_model.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/domain/tuition_repository.dart';

class FirestoreTuitionRepository implements TuitionRepository {
  FirestoreTuitionRepository({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : this._(firestore, functions);

  FirestoreTuitionRepository._(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _feesRef =>
      _firestore.collection(FirestoreCollections.tuitionFees);

  @override
  Stream<List<TuitionFee>> watchAllFees() {
    return _feesRef.orderBy('dueDate').snapshots().map(
      (QuerySnapshot<Map<String, dynamic>> snap) =>
          snap.docs.map(TuitionFeeModel.fromFirestore).toList(growable: false),
    );
  }

  @override
  Stream<List<TuitionFee>> watchFeesByStudentId(String studentId) {
    return _feesRef
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<TuitionFee> fees = snap.docs
              .map(TuitionFeeModel.fromFirestore)
              .toList(growable: true);
          fees.sort((TuitionFee a, TuitionFee b) => a.dueDate.compareTo(b.dueDate));
          return List<TuitionFee>.unmodifiable(fees);
        });
  }

  @override
  Stream<List<TuitionFee>> watchFeesByStudentUserId(String studentUserId) {
    return _feesRef
        .where('studentUserId', isEqualTo: studentUserId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<TuitionFee> fees = snap.docs
              .map(TuitionFeeModel.fromFirestore)
              .toList(growable: true);
          fees.sort((TuitionFee a, TuitionFee b) => a.dueDate.compareTo(b.dueDate));
          return List<TuitionFee>.unmodifiable(fees);
        });
  }

  @override
  Stream<List<TuitionLifecycleLog>> watchLifecycleLogs(String feeId) {
    return _feesRef
        .doc(feeId)
        .collection(FirestoreCollections.lifecycleLogs)
        .orderBy('performedAt', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snap) => snap.docs
              .map(TuitionFeeModel.lifecycleLogFromFirestore)
              .toList(growable: false),
        );
  }

  @override
  Future<String> createFee(CreateTuitionFeeInput input) async {
    try {
      final DocumentReference<Map<String, dynamic>> docRef = _feesRef.doc();
      await docRef.set(<String, dynamic>{
        'studentId': input.studentId,
        'studentUserId': input.studentUserId,
        'label': input.label.trim(),
        'academicYear': input.academicYear.trim(),
        'totalAmountCents': input.totalAmountCents,
        'paidAmountCents': 0,
        'currency': AppConstants.currency,
        'dueDate': Timestamp.fromDate(input.dueDate),
        'isArchived': false,
        'archivedAt': null,
        'archivedBy': null,
        'archiveReason': null,
        'reactivatedAt': null,
        'reactivatedBy': null,
        'reactivationReason': null,
        'reactivationCount': 0,
        'activeInstallmentPlanId': null,
        'createdBy': input.createdBy,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return docRef.id;
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> updateFeeMetadata(UpdateTuitionFeeMetadataInput input) async {
    try {
      final Map<String, dynamic> payload = <String, dynamic>{
        'label': input.label.trim(),
        'academicYear': input.academicYear.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (input.totalAmountCents != null) {
        payload['totalAmountCents'] = input.totalAmountCents;
      }
      if (input.dueDate != null) {
        payload['dueDate'] = Timestamp.fromDate(input.dueDate!);
      }
      await _feesRef.doc(input.feeId).update(payload);
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> setArchiveState({
    required String feeId,
    required bool archive,
    required String reason,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'setTuitionFeeArchiveState',
        );
        await callable.call(<String, dynamic>{
          'feeId': feeId,
          'archive': archive,
          'reason': reason.trim(),
        });
        return;
      }

      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final FieldValue now = FieldValue.serverTimestamp();
      await _firestore.runTransaction((Transaction tx) async {
        final DocumentReference<Map<String, dynamic>> feeRef = _feesRef.doc(
          feeId,
        );
        final DocumentSnapshot<Map<String, dynamic>> snap = await tx.get(
          feeRef,
        );
        if (!snap.exists) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Frais de scolarité introuvable.',
          );
        }
        final Map<String, dynamic> data = snap.data()!;
        final int currentReactivations =
            (data['reactivationCount'] as int?) ?? 0;

        if (archive) {
          tx.update(feeRef, <String, dynamic>{
            'isArchived': true,
            'archivedAt': now,
            'archivedBy': adminUid,
            'archiveReason': reason.trim(),
            'updatedAt': now,
          });
        } else {
          tx.update(feeRef, <String, dynamic>{
            'isArchived': false,
            'reactivatedAt': now,
            'reactivatedBy': adminUid,
            'reactivationReason': reason.trim(),
            'reactivationCount': currentReactivations + 1,
            'updatedAt': now,
          });
        }

        tx.set(
          feeRef.collection(FirestoreCollections.lifecycleLogs).doc(),
          <String, dynamic>{
            'action': archive ? 'archived' : 'reactivated',
            'performedBy': adminUid,
            'performedAt': now,
            'reason': reason.trim(),
          },
        );
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }
}

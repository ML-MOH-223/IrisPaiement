import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/features/installments/data/installment_model.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/domain/installment_repository.dart';
import 'package:scolapay/features/students/domain/student.dart';

class FirestoreInstallmentRepository implements InstallmentRepository {
  FirestoreInstallmentRepository({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : this._(firestore, functions);

  FirestoreInstallmentRepository._(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _plansRef =>
      _firestore.collection(FirestoreCollections.installmentPlans);

  CollectionReference<Map<String, dynamic>> get _installmentsRef =>
      _firestore.collection(FirestoreCollections.installments);

  static List<InstallmentPlan> _sortPlansDesc(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
    final List<InstallmentPlan> list = snap.docs
        .map(InstallmentModel.planFromFirestore)
        .toList(growable: true);
    list.sort(
      (InstallmentPlan a, InstallmentPlan b) =>
          b.createdAt.compareTo(a.createdAt),
    );
    return List<InstallmentPlan>.unmodifiable(list);
  }

  static List<InstallmentItem> _sortInstallmentsAsc(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
    final List<InstallmentItem> list = snap.docs
        .map(InstallmentModel.installmentFromFirestore)
        .toList(growable: true);
    list.sort((InstallmentItem a, InstallmentItem b) {
      final int dateCmp = a.dueDateKey.compareTo(b.dueDateKey);
      if (dateCmp != 0) {
        return dateCmp;
      }
      return a.sequenceNumber.compareTo(b.sequenceNumber);
    });
    return List<InstallmentItem>.unmodifiable(list);
  }

  @override
  Stream<List<InstallmentPlan>> watchAllPlans() {
    return _plansRef.snapshots().map(_sortPlansDesc);
  }

  @override
  Stream<List<InstallmentPlan>> watchPlansByStudentId(String studentId) {
    return _plansRef
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map(_sortPlansDesc);
  }

  @override
  Stream<List<InstallmentPlan>> watchPlansByStudentUserId(
    String studentUserId,
  ) {
    return _plansRef
        .where('studentUserId', isEqualTo: studentUserId)
        .snapshots()
        .map(_sortPlansDesc);
  }

  @override
  Stream<List<InstallmentItem>> watchAllInstallments() {
    return _installmentsRef.snapshots().map(_sortInstallmentsAsc);
  }

  @override
  Stream<List<InstallmentItem>> watchInstallmentsByPlanId(String planId) {
    return _installmentsRef
        .where('planId', isEqualTo: planId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<InstallmentItem> list = snap.docs
              .map(InstallmentModel.installmentFromFirestore)
              .toList(growable: true);
          list.sort(
            (InstallmentItem a, InstallmentItem b) =>
                a.sequenceNumber.compareTo(b.sequenceNumber),
          );
          return List<InstallmentItem>.unmodifiable(list);
        });
  }

  @override
  Stream<List<InstallmentItem>> watchInstallmentsByStudentId(String studentId) {
    return _installmentsRef
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map(_sortInstallmentsAsc);
  }

  @override
  Stream<List<InstallmentItem>> watchInstallmentsByStudentUserId(
    String studentUserId,
  ) {
    return _installmentsRef
        .where('studentUserId', isEqualTo: studentUserId)
        .snapshots()
        .map(_sortInstallmentsAsc);
  }

  @override
  Stream<List<InstallmentPlanHistoryEntry>> watchPlanHistory(String planId) {
    return _plansRef
        .doc(planId)
        .collection(FirestoreCollections.installmentPlanHistory)
        .orderBy('performedAt', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snap) => snap.docs
              .map(InstallmentModel.historyFromFirestore)
              .toList(growable: false),
        );
  }

  @override
  Future<void> setStudentInstallmentAuthorization({
    required String studentId,
    required InstallmentAuthorizationStatus status,
    required String reason,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'setStudentInstallmentAuthorization',
        );
        await callable.call(<String, dynamic>{
          'studentId': studentId,
          'status': status.value,
          'reason': reason.trim(),
        });
        return;
      }

      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final FieldValue now = FieldValue.serverTimestamp();
      final DocumentReference<Map<String, dynamic>> studentRef = _firestore
          .collection(FirestoreCollections.students)
          .doc(studentId);
      final DocumentSnapshot<Map<String, dynamic>> stuSnap = await studentRef
          .get();
      final String previousStatus =
          (stuSnap.data()?['installmentAuthorizationStatus'] as String?) ??
          InstallmentAuthorizationStatus.notAuthorized.value;
      final WriteBatch batch = _firestore.batch();
      batch.update(studentRef, <String, dynamic>{
        'installmentAuthorizationStatus': status.value,
        'installmentAuthUpdatedAt': now,
        'installmentAuthUpdatedBy': adminUid,
        'installmentAuthReason': reason.trim(),
        'updatedAt': now,
      });
      batch.set(
        studentRef.collection(FirestoreCollections.authorizationLogs).doc(),
        <String, dynamic>{
          'previousStatus': previousStatus,
          'newStatus': status.value,
          'performedBy': adminUid,
          'performedAt': now,
          'reason': reason.trim(),
        },
      );
      await batch.commit();
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<String> createInstallmentPlan({
    required String tuitionFeeId,
    required List<InstallmentDraft> installments,
    String? notes,
    String? reason,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'createInstallmentPlan',
        );
        final String trimmedNotes = notes?.trim() ?? '';
        final String trimmedReason = reason?.trim() ?? '';
        final HttpsCallableResult<dynamic> result = await callable.call(
          <String, dynamic>{
            'tuitionFeeId': tuitionFeeId,
            'installments': installments
                .map((InstallmentDraft d) => d.toPayload())
                .toList(growable: false),
            if (trimmedNotes.isNotEmpty) 'notes': trimmedNotes,
            if (trimmedReason.isNotEmpty) 'reason': trimmedReason,
          },
        );
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          result.data as Map<dynamic, dynamic>,
        );
        return data['planId'] as String;
      }

      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final FieldValue now = FieldValue.serverTimestamp();
      final DocumentReference<Map<String, dynamic>> feeRef = _firestore
          .collection(FirestoreCollections.tuitionFees)
          .doc(tuitionFeeId);
      final DocumentSnapshot<Map<String, dynamic>> feeSnap = await feeRef.get();
      if (!feeSnap.exists) {
        throw const AppFailure(
          code: 'not-found',
          message: 'Frais de scolarité introuvable.',
        );
      }
      final Map<String, dynamic> feeData = feeSnap.data()!;
      final String studentId = feeData['studentId'] as String;
      final String studentUserId = feeData['studentUserId'] as String;
      final String feeLabel = (feeData['label'] as String?) ?? 'Scolarité';
      final String academicYear =
          (feeData['academicYear'] as String?) ??
          AppConstants.defaultAcademicYear;
      final int feeTotalAmountCents =
          (feeData['totalAmountCents'] as int?) ?? 0;
      final int initialFeePaidAmountCents =
          (feeData['paidAmountCents'] as int?) ?? 0;
      final int plannedAmountCents = installments.fold<int>(
        0,
        (int sum, InstallmentDraft d) => sum + d.amountCents,
      );

      final DocumentReference<Map<String, dynamic>> planRef = _plansRef.doc();
      final WriteBatch batch = _firestore.batch();
      batch.set(planRef, <String, dynamic>{
        'studentId': studentId,
        'studentUserId': studentUserId,
        'tuitionFeeId': tuitionFeeId,
        'feeLabel': feeLabel,
        'academicYear': academicYear,
        'currency': AppConstants.currency,
        'feeTotalAmountCents': feeTotalAmountCents,
        'initialFeePaidAmountCents': initialFeePaidAmountCents,
        'plannedAmountCents': plannedAmountCents,
        'paidAmountCents': 0,
        'installmentsCount': installments.length,
        'status': 'active',
        'version': 1,
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
        'suspendedAt': null,
        'suspendedBy': null,
        'suspensionReason': null,
        'closedAt': null,
        'closedBy': null,
        'closeReason': null,
        'createdBy': adminUid,
        'updatedBy': adminUid,
        'createdAt': now,
        'updatedAt': now,
      });

      for (int i = 0; i < installments.length; i++) {
        final InstallmentDraft draft = installments[i];
        final DateTime dueDt = InstallmentScheduleHelper.fromDateKey(
          draft.dueDateKey,
        );
        batch.set(_installmentsRef.doc(), <String, dynamic>{
          'planId': planRef.id,
          'studentId': studentId,
          'studentUserId': studentUserId,
          'tuitionFeeId': tuitionFeeId,
          'feeLabel': feeLabel,
          'sequenceNumber': i + 1,
          'label': draft.label ?? 'Échéance ${i + 1} / ${installments.length}',
          'amountCents': draft.amountCents,
          'paidAmountCents': 0,
          'currency': AppConstants.currency,
          'dueDate': Timestamp.fromDate(dueDt),
          'dueDateKey': draft.dueDateKey,
          'status': 'pending',
          'planStatus': 'active',
          'paidAt': null,
          'supersededAt': null,
          'supersededByVersion': null,
          'createdAt': now,
          'updatedAt': now,
        });
      }

      batch.update(feeRef, <String, dynamic>{
        'activeInstallmentPlanId': planRef.id,
        'updatedAt': now,
      });

      batch.set(
        planRef.collection(FirestoreCollections.installmentPlanHistory).doc(),
        <String, dynamic>{
          'action': 'created',
          'version': 1,
          'performedBy': adminUid,
          'performedAt': now,
          'reason': (reason?.trim().isEmpty ?? true)
              ? 'Création de l’échéancier (${installments.length}×)'
              : reason!.trim(),
          'previousSnapshot': null,
          'newSnapshot': <String, dynamic>{
            'installmentsCount': installments.length,
            'plannedAmountCents': plannedAmountCents,
          },
        },
      );

      await batch.commit();
      return planRef.id;
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> updateInstallmentPlan({
    required String planId,
    required int expectedVersion,
    required String reason,
    required List<InstallmentDraft> installments,
    int? newFeeTotalAmountCents,
    String? notes,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'updateInstallmentPlan',
        );
        final String trimmedNotes = notes?.trim() ?? '';
        await callable.call(<String, dynamic>{
          'planId': planId,
          'expectedVersion': expectedVersion,
          'reason': reason.trim(),
          'installments': installments
              .map((InstallmentDraft d) => d.toPayload())
              .toList(growable: false),
          'newFeeTotalAmountCents': ?newFeeTotalAmountCents,
          if (notes != null)
            'notes': trimmedNotes.isEmpty ? null : trimmedNotes,
        });
        return;
      }

      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final FieldValue now = FieldValue.serverTimestamp();
      final DocumentReference<Map<String, dynamic>> planRef = _plansRef.doc(
        planId,
      );
      final DocumentSnapshot<Map<String, dynamic>> planSnap = await planRef
          .get();
      if (!planSnap.exists) {
        throw const AppFailure(
          code: 'not-found',
          message: 'Échéancier introuvable.',
        );
      }
      final Map<String, dynamic> planData = planSnap.data()!;
      final QuerySnapshot<Map<String, dynamic>> existingSnap =
          await _installmentsRef.where('planId', isEqualTo: planId).get();

      final Set<String> keptIds = installments
          .where((InstallmentDraft d) => d.id != null)
          .map((InstallmentDraft d) => d.id!)
          .toSet();
      final int plannedTotal = installments.fold<int>(
        0,
        (int sum, InstallmentDraft d) => sum + d.amountCents,
      );
      final int nextVersion = ((planData['version'] as int?) ?? 1) + 1;

      final WriteBatch batch = _firestore.batch();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in existingSnap.docs) {
        if (!keptIds.contains(doc.id)) {
          batch.update(doc.reference, <String, dynamic>{
            'status': 'superseded',
            'supersededAt': now,
            'supersededByVersion': nextVersion,
            'updatedAt': now,
          });
        }
      }

      for (int i = 0; i < installments.length; i++) {
        final InstallmentDraft draft = installments[i];
        final DateTime dueDt = InstallmentScheduleHelper.fromDateKey(
          draft.dueDateKey,
        );
        if (draft.id != null) {
          batch.update(_installmentsRef.doc(draft.id!), <String, dynamic>{
            'sequenceNumber': i + 1,
            'label': draft.label ?? 'Échéance ${i + 1} / ${installments.length}',
            'amountCents': draft.amountCents,
            'dueDate': Timestamp.fromDate(dueDt),
            'dueDateKey': draft.dueDateKey,
            'updatedAt': now,
          });
        } else {
          batch.set(_installmentsRef.doc(), <String, dynamic>{
            'planId': planId,
            'studentId': planData['studentId'],
            'studentUserId': planData['studentUserId'],
            'tuitionFeeId': planData['tuitionFeeId'],
            'feeLabel': planData['feeLabel'],
            'sequenceNumber': i + 1,
            'label': draft.label ?? 'Échéance ${i + 1} / ${installments.length}',
            'amountCents': draft.amountCents,
            'paidAmountCents': 0,
            'currency': AppConstants.currency,
            'dueDate': Timestamp.fromDate(dueDt),
            'dueDateKey': draft.dueDateKey,
            'status': 'pending',
            'planStatus': planData['status'] ?? 'active',
            'paidAt': null,
            'supersededAt': null,
            'supersededByVersion': null,
            'createdAt': now,
            'updatedAt': now,
          });
        }
      }

      batch.update(planRef, <String, dynamic>{
        'plannedAmountCents': plannedTotal,
        'installmentsCount': installments.length,
        'version': nextVersion,
        if (notes != null)
          'notes': notes.trim().isEmpty ? null : notes.trim(),
        'updatedBy': adminUid,
        'updatedAt': now,
      });

      batch.set(
        planRef.collection(FirestoreCollections.installmentPlanHistory).doc(),
        <String, dynamic>{
          'action': 'updated',
          'version': nextVersion,
          'performedBy': adminUid,
          'performedAt': now,
          'reason': reason.trim(),
          'previousSnapshot': <String, dynamic>{
            'version': planData['version'] ?? 1,
          },
          'newSnapshot': <String, dynamic>{
            'version': nextVersion,
            'installmentsCount': installments.length,
            'plannedAmountCents': plannedTotal,
          },
        },
      );

      await batch.commit();
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> setInstallmentPlanStatus({
    required String planId,
    required InstallmentPlanStatusAction action,
    required String reason,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'setInstallmentPlanStatus',
        );
        await callable.call(<String, dynamic>{
          'planId': planId,
          'action': action.value,
          'reason': reason.trim(),
        });
        return;
      }

      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final FieldValue now = FieldValue.serverTimestamp();
      final DocumentReference<Map<String, dynamic>> planRef = _plansRef.doc(
        planId,
      );
      final DocumentSnapshot<Map<String, dynamic>> planSnap = await planRef
          .get();
      if (!planSnap.exists) {
        throw const AppFailure(
          code: 'not-found',
          message: 'Échéancier introuvable.',
        );
      }
      final Map<String, dynamic> planData = planSnap.data()!;
      final String nextStatus = switch (action) {
        InstallmentPlanStatusAction.suspend => 'suspended',
        InstallmentPlanStatusAction.resume => 'active',
        InstallmentPlanStatusAction.close => 'closed',
      };
      final int nextVersion = ((planData['version'] as int?) ?? 1) + 1;
      final QuerySnapshot<Map<String, dynamic>> instSnap =
          await _installmentsRef.where('planId', isEqualTo: planId).get();

      final WriteBatch batch = _firestore.batch();
      final Map<String, dynamic> planStatusUpdate = <String, dynamic>{
        'status': nextStatus,
        'version': nextVersion,
        'updatedBy': adminUid,
        'updatedAt': now,
      };
      if (action == InstallmentPlanStatusAction.suspend) {
        planStatusUpdate['suspendedAt'] = now;
        planStatusUpdate['suspendedBy'] = adminUid;
        planStatusUpdate['suspensionReason'] = reason.trim();
      } else if (action == InstallmentPlanStatusAction.close) {
        planStatusUpdate['closedAt'] = now;
        planStatusUpdate['closedBy'] = adminUid;
        planStatusUpdate['closeReason'] = reason.trim();
      }
      batch.update(planRef, planStatusUpdate);
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in instSnap.docs) {
        batch.update(doc.reference, <String, dynamic>{
          'planStatus': nextStatus,
          'updatedAt': now,
        });
      }
      if (action == InstallmentPlanStatusAction.close) {
        final String feeId = planData['tuitionFeeId'] as String;
        batch.update(
          _firestore.collection(FirestoreCollections.tuitionFees).doc(feeId),
          <String, dynamic>{'activeInstallmentPlanId': null, 'updatedAt': now},
        );
      }
      batch.set(
        planRef.collection(FirestoreCollections.installmentPlanHistory).doc(),
        <String, dynamic>{
          'action': action.value,
          'version': nextVersion,
          'performedBy': adminUid,
          'performedAt': now,
          'reason': reason.trim(),
          'previousSnapshot': <String, dynamic>{
            'status': planData['status'] ?? 'active',
          },
          'newSnapshot': <String, dynamic>{'status': nextStatus},
        },
      );
      await batch.commit();
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<int> triggerInstallmentRemindersCheck() async {
    if (!AppConstants.useCloudFunctions) {
      return 0;
    }
    try {
      final HttpsCallable callable = _functions.httpsCallable(
        'triggerInstallmentRemindersCheck',
      );
      final HttpsCallableResult<dynamic> result = await callable.call();
      final Map<String, dynamic> data = Map<String, dynamic>.from(
        result.data as Map<dynamic, dynamic>,
      );
      return (data['sentCount'] as int?) ?? 0;
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }
}

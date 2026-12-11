import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/features/payments/data/payment_model.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';

class FirestorePaymentRepository implements PaymentRepository {
  FirestorePaymentRepository({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : this._(firestore, functions);

  FirestorePaymentRepository._(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _paymentsRef =>
      _firestore.collection(FirestoreCollections.payments);

  @override
  Stream<List<Payment>> watchAllPayments() {
    return _paymentsRef.orderBy('paidAt', descending: true).snapshots().map(
      (QuerySnapshot<Map<String, dynamic>> snap) =>
          snap.docs.map(PaymentModel.fromFirestore).toList(growable: false),
    );
  }

  @override
  Stream<List<Payment>> watchPaymentsByStudentId(String studentId) {
    return _paymentsRef
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<Payment> items = snap.docs
              .map(PaymentModel.fromFirestore)
              .toList(growable: true);
          items.sort((Payment a, Payment b) => b.paidAt.compareTo(a.paidAt));
          return List<Payment>.unmodifiable(items);
        });
  }

  @override
  Stream<List<Payment>> watchPaymentsByStudentUserId(String studentUserId) {
    return _paymentsRef
        .where('studentUserId', isEqualTo: studentUserId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<Payment> items = snap.docs
              .map(PaymentModel.fromFirestore)
              .toList(growable: true);
          items.sort((Payment a, Payment b) => b.paidAt.compareTo(a.paidAt));
          return List<Payment>.unmodifiable(items);
        });
  }

  @override
  Future<RecordPaymentResult> recordPayment(RecordPaymentInput input) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'recordPayment',
        );
        final String trimmedNotes = input.notes?.trim() ?? '';
        final HttpsCallableResult<dynamic> result = await callable.call(
          <String, dynamic>{
            'clientRequestId': input.clientRequestId,
            'tuitionFeeId': input.tuitionFeeId,
            'installmentId': input.installmentId,
            'amountCents': input.amountCents,
            'paidAtMillis': input.paidAt.toUtc().millisecondsSinceEpoch,
            'method': input.method.value,
            'reference': input.reference.trim(),
            'notes': trimmedNotes.isEmpty ? null : trimmedNotes,
          },
        );

        final Map<String, dynamic> data = Map<String, dynamic>.from(
          result.data as Map<dynamic, dynamic>,
        );

        return RecordPaymentResult(
          paymentId: data['paymentId'] as String,
          receiptId: data['receiptId'] as String,
          receiptStatus: ReceiptStatus.fromValue(
            data['receiptStatus'] as String?,
          ),
          idempotentReplay: (data['idempotentReplay'] as bool?) ?? false,
        );
      }

      // Mode Spark (sans Cloud Functions) : transaction Firestore atomique directe.
      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final String trimmedNotes = input.notes?.trim() ?? '';
      final String? notes = trimmedNotes.isEmpty ? null : trimmedNotes;
      final Timestamp paidAtTs = Timestamp.fromDate(input.paidAt);

      return await _firestore.runTransaction((Transaction tx) async {
        final DocumentReference<Map<String, dynamic>> paymentRef = _paymentsRef
            .doc(input.clientRequestId);
        final DocumentReference<Map<String, dynamic>> receiptRef = _firestore
            .collection(FirestoreCollections.receipts)
            .doc(input.clientRequestId);
        final DocumentReference<Map<String, dynamic>> feeRef = _firestore
            .collection(FirestoreCollections.tuitionFees)
            .doc(input.tuitionFeeId);

        final DocumentSnapshot<Map<String, dynamic>> existingSnap = await tx
            .get(paymentRef);
        if (existingSnap.exists) {
          return RecordPaymentResult(
            paymentId: input.clientRequestId,
            receiptId: input.clientRequestId,
            receiptStatus: ReceiptStatus.fromValue(
              existingSnap.data()?['receiptStatus'] as String?,
            ),
            idempotentReplay: true,
          );
        }

        final DocumentSnapshot<Map<String, dynamic>> feeSnap = await tx.get(
          feeRef,
        );
        if (!feeSnap.exists) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Frais de scolarité introuvable.',
          );
        }
        final Map<String, dynamic> feeData = feeSnap.data()!;
        if (feeData['isArchived'] == true) {
          throw const AppFailure(
            code: 'failed-precondition',
            message: 'Impossible d’enregistrer un paiement sur un frais archivé.',
          );
        }

        final String studentId = feeData['studentId'] as String;
        final String studentUserId = feeData['studentUserId'] as String;
        final int currentPaid = (feeData['paidAmountCents'] as int?) ?? 0;
        final int nextPaid = currentPaid + input.amountCents;
        final String? activePlanId =
            (feeData['activeInstallmentPlanId'] as String?)?.isNotEmpty == true
            ? feeData['activeInstallmentPlanId'] as String
            : null;

        DocumentReference<Map<String, dynamic>>? planRef;
        DocumentReference<Map<String, dynamic>>? instRef;
        Map<String, dynamic>? planData;
        Map<String, dynamic>? instData;

        if (activePlanId != null && input.installmentId != null) {
          planRef = _firestore
              .collection(FirestoreCollections.installmentPlans)
              .doc(activePlanId);
          instRef = _firestore
              .collection(FirestoreCollections.installments)
              .doc(input.installmentId!);
          final DocumentSnapshot<Map<String, dynamic>> planSnap = await tx.get(
            planRef,
          );
          final DocumentSnapshot<Map<String, dynamic>> instSnap = await tx.get(
            instRef,
          );
          if (planSnap.exists) {
            planData = planSnap.data();
          }
          if (instSnap.exists) {
            instData = instSnap.data();
          }
        }

        final FieldValue now = FieldValue.serverTimestamp();
        final String receiptNumber =
            'REC-${input.paidAt.year}-${input.clientRequestId.substring(0, 6).toUpperCase()}';

        tx.set(paymentRef, <String, dynamic>{
          'studentId': studentId,
          'studentUserId': studentUserId,
          'tuitionFeeId': input.tuitionFeeId,
          'installmentPlanId': activePlanId,
          'installmentId': input.installmentId,
          'amountCents': input.amountCents,
          'currency': AppConstants.currency,
          'paidAt': paidAtTs,
          'method': input.method.value,
          'reference': input.reference.trim(),
          'status': 'validated',
          'notes': notes,
          'receiptId': input.clientRequestId,
          'receiptStatus': 'pending',
          'recordedBy': adminUid,
          'cancelledAt': null,
          'cancelledBy': null,
          'cancellationReason': null,
          'createdAt': now,
          'updatedAt': now,
        });

        final Map<String, dynamic> feeUpdate = <String, dynamic>{
          'paidAmountCents': nextPaid,
          'updatedAt': now,
        };

        if (planRef != null &&
            instRef != null &&
            planData != null &&
            instData != null) {
          final int instAmt = (instData['amountCents'] as int?) ?? 0;
          final int instCurPaid = (instData['paidAmountCents'] as int?) ?? 0;
          final int nextInstPaid = instCurPaid + input.amountCents;
          final String nextInstStatus =
              nextInstPaid >= instAmt ? 'paid' : 'partial';

          final int planPlanned = (planData['plannedAmountCents'] as int?) ?? 0;
          final int planCurPaid = (planData['paidAmountCents'] as int?) ?? 0;
          final int nextPlanPaid = planCurPaid + input.amountCents;
          final String nextPlanStatus =
              nextPlanPaid >= planPlanned ? 'completed' : 'active';

          if (nextPlanStatus == 'completed') {
            feeUpdate['activeInstallmentPlanId'] = null;
          }

          tx.update(instRef, <String, dynamic>{
            'paidAmountCents': nextInstPaid,
            'status': nextInstStatus,
            'planStatus': nextPlanStatus,
            'paidAt': nextInstStatus == 'paid' ? paidAtTs : null,
            'updatedAt': now,
          });

          tx.update(planRef, <String, dynamic>{
            'paidAmountCents': nextPlanPaid,
            'status': nextPlanStatus,
            'updatedBy': adminUid,
            'updatedAt': now,
          });
        }

        tx.update(feeRef, feeUpdate);

        tx.set(receiptRef, <String, dynamic>{
          'receiptNumber': receiptNumber,
          'paymentId': input.clientRequestId,
          'paymentReference': input.reference.trim(),
          'studentId': studentId,
          'studentUserId': studentUserId,
          'amountCents': input.amountCents,
          'currency': AppConstants.currency,
          'status': 'pending',
          'pdfStoragePath':
              'receipts/$studentUserId/${input.clientRequestId}.pdf',
          'pdfUrl': null,
          'generationAttempts': 0,
          'lastError':
              'Génération PDF serveur disponible après activation des Cloud Functions.',
          'generatedAt': null,
          'voidedAt': null,
          'voidedBy': null,
          'voidReason': null,
          'issuedAt': now,
          'issuedBy': adminUid,
          'updatedAt': now,
        });

        tx.set(
          _firestore.collection(FirestoreCollections.notifications).doc(),
          <String, dynamic>{
            'userId': studentUserId,
            'title': 'Paiement validé',
            'body':
                'Votre paiement de ${CurrencyFormatter.formatCents(input.amountCents)} (réf. ${input.reference.trim()}) a été validé par l’administration.',
            'type': 'payment_recorded',
            'relatedPaymentId': input.clientRequestId,
            'relatedTuitionFeeId': input.tuitionFeeId,
            'relatedInstallmentPlanId': activePlanId,
            'relatedInstallmentId': input.installmentId,
            'isRead': false,
            'readAt': null,
            'createdAt': now,
          },
        );

        return RecordPaymentResult(
          paymentId: input.clientRequestId,
          receiptId: input.clientRequestId,
          receiptStatus: ReceiptStatus.pending,
          idempotentReplay: false,
        );
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> cancelPayment({
    required String paymentId,
    required String reason,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'cancelPayment',
        );
        await callable.call(<String, dynamic>{
          'paymentId': paymentId,
          'reason': reason.trim(),
        });
        return;
      }

      final String adminUid = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
      final FieldValue now = FieldValue.serverTimestamp();

      await _firestore.runTransaction((Transaction tx) async {
        final DocumentReference<Map<String, dynamic>> paymentRef = _paymentsRef
            .doc(paymentId);
        final DocumentReference<Map<String, dynamic>> receiptRef = _firestore
            .collection(FirestoreCollections.receipts)
            .doc(paymentId);
        final DocumentSnapshot<Map<String, dynamic>> paySnap = await tx.get(
          paymentRef,
        );
        if (!paySnap.exists) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Paiement introuvable.',
          );
        }
        final Map<String, dynamic> payData = paySnap.data()!;
        if (payData['status'] != 'validated') {
          throw const AppFailure(
            code: 'failed-precondition',
            message: 'Ce paiement est déjà annulé.',
          );
        }

        final String feeId = payData['tuitionFeeId'] as String;
        final String studentUserId = payData['studentUserId'] as String;
        final int amountCents = (payData['amountCents'] as int?) ?? 0;
        final String? planId = payData['installmentPlanId'] as String?;
        final String? instId = payData['installmentId'] as String?;

        final DocumentReference<Map<String, dynamic>> feeRef = _firestore
            .collection(FirestoreCollections.tuitionFees)
            .doc(feeId);
        final DocumentSnapshot<Map<String, dynamic>> feeSnap = await tx.get(
          feeRef,
        );
        final DocumentSnapshot<Map<String, dynamic>> receiptSnap = await tx.get(
          receiptRef,
        );

        DocumentReference<Map<String, dynamic>>? planRef;
        DocumentReference<Map<String, dynamic>>? instRef;
        DocumentSnapshot<Map<String, dynamic>>? planSnap;
        DocumentSnapshot<Map<String, dynamic>>? instSnap;

        if (planId != null && planId.isNotEmpty) {
          planRef = _firestore
              .collection(FirestoreCollections.installmentPlans)
              .doc(planId);
          planSnap = await tx.get(planRef);
        }
        if (instId != null && instId.isNotEmpty) {
          instRef = _firestore
              .collection(FirestoreCollections.installments)
              .doc(instId);
          instSnap = await tx.get(instRef);
        }

        tx.update(paymentRef, <String, dynamic>{
          'status': 'cancelled',
          'receiptStatus': 'voided',
          'cancelledAt': now,
          'cancelledBy': adminUid,
          'cancellationReason': reason.trim(),
          'updatedAt': now,
        });

        if (feeSnap.exists) {
          final int curPaid = (feeSnap.data()?['paidAmountCents'] as int?) ?? 0;
          final int nextPaid = (curPaid - amountCents).clamp(0, curPaid);
          final Map<String, dynamic> feeUpdate = <String, dynamic>{
            'paidAmountCents': nextPaid,
            'updatedAt': now,
          };
          if (planSnap != null &&
              planSnap.exists &&
              planSnap.data()?['status'] == 'completed' &&
              feeSnap.data()?['activeInstallmentPlanId'] == null) {
            feeUpdate['activeInstallmentPlanId'] = planId;
          }
          tx.update(feeRef, feeUpdate);
        }

        if (instRef != null && instSnap != null && instSnap.exists) {
          final Map<String, dynamic> instData = instSnap.data()!;
          final int curInstPaid = (instData['paidAmountCents'] as int?) ?? 0;
          final int nextInstPaid = (curInstPaid - amountCents).clamp(
            0,
            curInstPaid,
          );
          final int instAmt = (instData['amountCents'] as int?) ?? 0;
          final String nextInstStatus = nextInstPaid == 0
              ? 'pending'
              : (nextInstPaid >= instAmt ? 'paid' : 'partial');
          tx.update(instRef, <String, dynamic>{
            'paidAmountCents': nextInstPaid,
            'status': nextInstStatus,
            'planStatus': 'active',
            'paidAt': nextInstStatus == 'paid' ? instData['paidAt'] : null,
            'updatedAt': now,
          });
        }

        if (planRef != null && planSnap != null && planSnap.exists) {
          final Map<String, dynamic> planData = planSnap.data()!;
          final int curPlanPaid = (planData['paidAmountCents'] as int?) ?? 0;
          final int nextPlanPaid = (curPlanPaid - amountCents).clamp(
            0,
            curPlanPaid,
          );
          final int planned = (planData['plannedAmountCents'] as int?) ?? 0;
          final String nextStatus =
              planData['status'] == 'completed' && nextPlanPaid < planned
              ? 'active'
              : (planData['status'] as String? ?? 'active');
          tx.update(planRef, <String, dynamic>{
            'paidAmountCents': nextPlanPaid,
            'status': nextStatus,
            'updatedBy': adminUid,
            'updatedAt': now,
          });
        }

        if (receiptSnap.exists) {
          tx.update(receiptRef, <String, dynamic>{
            'status': 'voided',
            'voidedAt': now,
            'voidedBy': adminUid,
            'voidReason': reason.trim(),
            'updatedAt': now,
          });
        }

        tx.set(
          _firestore.collection(FirestoreCollections.notifications).doc(),
          <String, dynamic>{
            'userId': studentUserId,
            'title': 'Paiement annulé',
            'body':
                'Le paiement de ${CurrencyFormatter.formatCents(amountCents)} a été annulé par l’administration.',
            'type': 'payment_cancelled',
            'relatedPaymentId': paymentId,
            'relatedTuitionFeeId': feeId,
            'relatedInstallmentPlanId': planId,
            'relatedInstallmentId': instId,
            'isRead': false,
            'readAt': null,
            'createdAt': now,
          },
        );
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }
}

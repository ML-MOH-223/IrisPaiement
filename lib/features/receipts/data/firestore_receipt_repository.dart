import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/receipts/data/local_receipt_pdf_builder.dart';
import 'package:scolapay/features/receipts/data/receipt_model.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/domain/receipt_repository.dart';

class FirestoreReceiptRepository implements ReceiptRepository {
  FirestoreReceiptRepository({
    required FirebaseFirestore firestore,
    required FirebaseStorage storage,
    required FirebaseFunctions functions,
  }) : this._(firestore, storage, functions);

  FirestoreReceiptRepository._(this._firestore, this._storage, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;

  static const int _maxPdfBytes = 5 * 1024 * 1024;

  CollectionReference<Map<String, dynamic>> get _receiptsRef =>
      _firestore.collection(FirestoreCollections.receipts);

  @override
  Stream<List<Receipt>> watchAllReceipts() {
    return _receiptsRef.orderBy('issuedAt', descending: true).snapshots().map(
      (QuerySnapshot<Map<String, dynamic>> snap) =>
          snap.docs.map(ReceiptModel.fromFirestore).toList(growable: false),
    );
  }

  @override
  Stream<List<Receipt>> watchReceiptsByStudentId(String studentId) {
    return _receiptsRef
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<Receipt> items = snap.docs
              .map(ReceiptModel.fromFirestore)
              .toList(growable: true);
          items.sort((Receipt a, Receipt b) => b.issuedAt.compareTo(a.issuedAt));
          return List<Receipt>.unmodifiable(items);
        });
  }

  @override
  Stream<List<Receipt>> watchReceiptsByStudentUserId(String studentUserId) {
    return _receiptsRef
        .where('studentUserId', isEqualTo: studentUserId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<Receipt> items = snap.docs
              .map(ReceiptModel.fromFirestore)
              .toList(growable: true);
          items.sort((Receipt a, Receipt b) => b.issuedAt.compareTo(a.issuedAt));
          return List<Receipt>.unmodifiable(items);
        });
  }

  @override
  Future<Uint8List> downloadReceiptPdf(Receipt receipt) async {
    if (!receipt.isReady) {
      throw const AppFailure(
        code: 'failed-precondition',
        message: 'Ce reçu PDF n’est pas disponible au téléchargement.',
      );
    }
    try {
      if (AppConstants.useCloudFunctions) {
        final Uint8List? bytes = await _storage
            .ref(receipt.pdfStoragePath)
            .getData(_maxPdfBytes);
        if (bytes == null || bytes.isEmpty) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Fichier PDF introuvable sur le serveur.',
          );
        }
        return bytes;
      }

      // Mode Spark (sans Cloud Functions / Storage) : génération PDF locale
      // à partir des documents Firestore vérifiés.
      return await _buildLocalReceiptPdf(receipt);
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  Future<Uint8List> _buildLocalReceiptPdf(Receipt receipt) async {
    final DocumentSnapshot<Map<String, dynamic>> paymentSnap = await _firestore
        .collection(FirestoreCollections.payments)
        .doc(receipt.paymentId)
        .get();
    final Map<String, dynamic> paymentData =
        paymentSnap.data() ?? <String, dynamic>{};

    final DocumentSnapshot<Map<String, dynamic>> studentSnap = await _firestore
        .collection(FirestoreCollections.students)
        .doc(receipt.studentId)
        .get();
    final Map<String, dynamic> studentData =
        studentSnap.data() ?? <String, dynamic>{};

    final String? tuitionFeeId = paymentData['tuitionFeeId'] as String?;
    Map<String, dynamic> feeData = <String, dynamic>{};
    if (tuitionFeeId != null && tuitionFeeId.isNotEmpty) {
      final DocumentSnapshot<Map<String, dynamic>> feeSnap = await _firestore
          .collection(FirestoreCollections.tuitionFees)
          .doc(tuitionFeeId)
          .get();
      feeData = feeSnap.data() ?? <String, dynamic>{};
    }

    final String firstName = (studentData['firstName'] as String?) ?? '';
    final String lastName = (studentData['lastName'] as String?) ?? '';
    final String fullName = '$firstName $lastName'.trim();

    final Timestamp? paidAtTs = paymentData['paidAt'] as Timestamp?;
    final DateTime paidAt = paidAtTs?.toDate() ?? receipt.issuedAt;

    final int feeTotalCents =
        (feeData['totalAmountCents'] as int?) ?? receipt.amountCents;
    final int feePaidCents =
        (feeData['paidAmountCents'] as int?) ?? receipt.amountCents;

    return LocalReceiptPdfBuilder.build(
      LocalReceiptPdfData(
        receipt: receipt,
        studentFullName: fullName.isEmpty ? 'Étudiant ScolaPay' : fullName,
        studentNumber: (studentData['studentNumber'] as String?) ?? '-',
        studentEmail: (studentData['email'] as String?) ?? '-',
        studentProgram: studentData['program'] as String?,
        academicYear:
            (feeData['academicYear'] as String?) ??
            (studentData['academicYear'] as String?) ??
            '-',
        feeLabel: (feeData['label'] as String?) ?? 'Frais de scolarité',
        paymentMethod: PaymentMethod.fromValue(
          paymentData['method'] as String?,
        ),
        paidAt: paidAt,
        feeTotalAmountCents: feeTotalCents,
        feePaidAmountCents: feePaidCents,
        paymentNotes: paymentData['notes'] as String?,
      ),
    );
  }

  @override
  Future<ReceiptStatus> retryReceiptGeneration({
    required String paymentId,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'retryReceiptGeneration',
        );
        final HttpsCallableResult<dynamic> result = await callable.call(
          <String, dynamic>{'paymentId': paymentId},
        );
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          result.data as Map<dynamic, dynamic>,
        );
        return ReceiptStatus.fromValue(data['receiptStatus'] as String?);
      }

      // Mode Spark : active le reçu directement dans Firestore pour permettre
      // l'aperçu, l'impression et le téléchargement PDF immédiat.
      final DocumentReference<Map<String, dynamic>> paymentRef = _firestore
          .collection(FirestoreCollections.payments)
          .doc(paymentId);
      final DocumentReference<Map<String, dynamic>> receiptRef = _receiptsRef
          .doc(paymentId);

      return await _firestore.runTransaction<ReceiptStatus>((
        Transaction tx,
      ) async {
        final DocumentSnapshot<Map<String, dynamic>> paymentSnap = await tx.get(
          paymentRef,
        );
        if (!paymentSnap.exists) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Paiement introuvable.',
          );
        }
        final Map<String, dynamic> paymentData = paymentSnap.data()!;
        if ((paymentData['status'] as String?) != 'validated') {
          throw const AppFailure(
            code: 'failed-precondition',
            message: 'Impossible de générer un reçu pour un paiement annulé.',
          );
        }

        final DocumentSnapshot<Map<String, dynamic>> receiptSnap = await tx.get(
          receiptRef,
        );
        if (!receiptSnap.exists) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Reçu introuvable.',
          );
        }
        final Map<String, dynamic> receiptData = receiptSnap.data()!;
        if ((receiptData['status'] as String?) == 'voided') {
          throw const AppFailure(
            code: 'failed-precondition',
            message: 'Ce reçu a été annulé et ne peut plus être régénéré.',
          );
        }

        final int attempts = (receiptData['generationAttempts'] as int?) ?? 0;
        final FieldValue now = FieldValue.serverTimestamp();

        tx.update(receiptRef, <String, dynamic>{
          'status': 'ready',
          'pdfUrl': null,
          'generationAttempts': attempts + 1,
          'lastError': null,
          'generatedAt': now,
          'updatedAt': now,
        });

        tx.update(paymentRef, <String, dynamic>{
          'receiptStatus': 'ready',
          'updatedAt': now,
        });

        return ReceiptStatus.ready;
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }
}

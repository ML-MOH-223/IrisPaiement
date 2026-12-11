import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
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
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<ReceiptStatus> retryReceiptGeneration({
    required String paymentId,
  }) async {
    try {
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
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }
}

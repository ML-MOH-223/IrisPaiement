import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/features/notifications/data/app_notification_model.dart';
import 'package:scolapay/features/notifications/domain/app_notification.dart';
import 'package:scolapay/features/notifications/domain/notification_repository.dart';

class FirestoreNotificationRepository implements NotificationRepository {
  FirestoreNotificationRepository({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : this._(firestore, functions);

  FirestoreNotificationRepository._(this._firestore, this._functions);

  static const int _maxTokensPerUser = 10;
  static const int _maxBatchSize = 450;

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _notificationsRef =>
      _firestore.collection(FirestoreCollections.notifications);

  @override
  Stream<List<AppNotification>> watchUserNotifications(String userId) {
    return _notificationsRef
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<AppNotification> items = snap.docs
              .map(AppNotificationModel.fromFirestore)
              .toList(growable: true);
          items.sort(
            (AppNotification a, AppNotification b) =>
                b.createdAt.compareTo(a.createdAt),
          );
          return List<AppNotification>.unmodifiable(items);
        });
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    try {
      await _notificationsRef.doc(notificationId).update(<String, dynamic>{
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> markAllAsRead(List<AppNotification> unreadNotifications) async {
    final List<AppNotification> toMark = unreadNotifications
        .where((AppNotification item) => !item.isRead)
        .toList(growable: false);
    if (toMark.isEmpty) {
      return;
    }
    try {
      for (int offset = 0; offset < toMark.length; offset += _maxBatchSize) {
        final int end = (offset + _maxBatchSize < toMark.length)
            ? offset + _maxBatchSize
            : toMark.length;
        final WriteBatch batch = _firestore.batch();
        for (int i = offset; i < end; i++) {
          batch.update(_notificationsRef.doc(toMark[i].id), <String, dynamic>{
            'isRead': true,
            'readAt': FieldValue.serverTimestamp(),
          });
        }
        await batch.commit();
      }
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> sendPaymentReminder({
    required String tuitionFeeId,
    String? message,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'sendPaymentReminder',
        );
        final String trimmed = message?.trim() ?? '';
        await callable.call(<String, dynamic>{
          'tuitionFeeId': tuitionFeeId,
          if (trimmed.isNotEmpty) 'message': trimmed,
        });
        return;
      }

      final DocumentSnapshot<Map<String, dynamic>> feeSnap = await _firestore
          .collection(FirestoreCollections.tuitionFees)
          .doc(tuitionFeeId)
          .get();
      if (!feeSnap.exists) {
        throw const AppFailure(
          code: 'not-found',
          message: 'Frais de scolarité introuvable.',
        );
      }
      final Map<String, dynamic> feeData = feeSnap.data()!;
      final String studentUserId = feeData['studentUserId'] as String;
      final String label = (feeData['label'] as String?) ?? 'Scolarité';
      final String trimmed = message?.trim() ?? '';

      await _notificationsRef.doc().set(<String, dynamic>{
        'userId': studentUserId,
        'title': 'Rappel de paiement',
        'body': trimmed.isNotEmpty
            ? trimmed
            : 'Rappel de l’administration concernant votre frais « $label ». Merci de procéder au règlement.',
        'type': 'payment_reminder',
        'relatedPaymentId': null,
        'relatedTuitionFeeId': tuitionFeeId,
        'relatedInstallmentPlanId': feeData['activeInstallmentPlanId'],
        'relatedInstallmentId': null,
        'isRead': false,
        'readAt': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<int> sendGroupPaymentReminder({
    required List<BulkNotificationRecipient> recipients,
    required String title,
    required String message,
  }) async {
    final String cleanTitle = title.trim();
    final String cleanMessage = message.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 150) {
      throw const AppFailure(
        code: 'invalid-argument',
        message: 'Le titre doit contenir entre 1 et 150 caractères.',
      );
    }
    if (cleanMessage.isEmpty || cleanMessage.length > 500) {
      throw const AppFailure(
        code: 'invalid-argument',
        message: 'Le message doit contenir entre 1 et 500 caractères.',
      );
    }

    // Déduplication par userId pour ne jamais envoyer de doublon au même étudiant.
    final Map<String, BulkNotificationRecipient> uniqueByUid =
        <String, BulkNotificationRecipient>{};
    for (final BulkNotificationRecipient r in recipients) {
      if (r.studentUserId.trim().isNotEmpty) {
        uniqueByUid.putIfAbsent(r.studentUserId, () => r);
      }
    }
    final List<BulkNotificationRecipient> targets = uniqueByUid.values.toList(
      growable: false,
    );
    if (targets.isEmpty) {
      return 0;
    }

    try {
      if (AppConstants.useCloudFunctions) {
        int sent = 0;
        for (final BulkNotificationRecipient target in targets) {
          final String body = _formatRecipientBody(cleanMessage, target);
          if (target.relatedTuitionFeeId != null &&
              target.relatedTuitionFeeId!.isNotEmpty) {
            await sendPaymentReminder(
              tuitionFeeId: target.relatedTuitionFeeId!,
              message: body,
            );
            sent++;
          }
        }
        return sent;
      }

      // Mode Spark : création groupée par lots de 450 écritures atomiques.
      final FieldValue now = FieldValue.serverTimestamp();
      for (int offset = 0; offset < targets.length; offset += _maxBatchSize) {
        final int end = (offset + _maxBatchSize < targets.length)
            ? offset + _maxBatchSize
            : targets.length;
        final WriteBatch batch = _firestore.batch();
        for (int i = offset; i < end; i++) {
          final BulkNotificationRecipient target = targets[i];
          final String body = _formatRecipientBody(cleanMessage, target);
          batch.set(_notificationsRef.doc(), <String, dynamic>{
            'userId': target.studentUserId,
            'title': cleanTitle,
            'body': body,
            'type': target.isOverdue
                ? 'installment_overdue'
                : 'payment_reminder',
            'relatedPaymentId': null,
            'relatedTuitionFeeId': target.relatedTuitionFeeId,
            'relatedInstallmentPlanId': null,
            'relatedInstallmentId': null,
            'isRead': false,
            'readAt': null,
            'createdAt': now,
          });
        }
        await batch.commit();
      }
      return targets.length;
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  static String _formatRecipientBody(
    String template,
    BulkNotificationRecipient recipient,
  ) {
    final String amountText = CurrencyFormatter.formatCents(
      recipient.remainingAmountCents,
    );
    String rendered = template.replaceAll('{montant}', amountText);
    if (!template.contains('{montant}') && recipient.remainingAmountCents > 0) {
      final String suffix = ' Solde restant : $amountText.';
      if (rendered.length + suffix.length <= 500) {
        rendered = '$rendered$suffix';
      }
    }
    if (rendered.length > 500) {
      rendered = rendered.substring(0, 500);
    }
    return rendered;
  }

  @override
  Future<void> registerDeviceFcmToken({
    required String uid,
    required String token,
  }) async {
    final String cleaned = token.trim();
    if (cleaned.isEmpty || cleaned.length > 512) {
      return;
    }
    try {
      final DocumentReference<Map<String, dynamic>> userRef = _firestore
          .collection(FirestoreCollections.users)
          .doc(uid);
      final DocumentSnapshot<Map<String, dynamic>> snap = await userRef.get();
      if (!snap.exists) {
        return;
      }
      final List<dynamic> rawTokens =
          (snap.data()?['fcmTokens'] as List<dynamic>?) ?? const <dynamic>[];
      final List<String> tokens = rawTokens
          .whereType<String>()
          .where((String t) => t != cleaned && t.trim().isNotEmpty)
          .toList(growable: true);
      tokens.add(cleaned);
      // Conserve au plus 10 jetons récents (conforme à firestore.rules).
      final List<String> capped = tokens.length > _maxTokensPerUser
          ? tokens.sublist(tokens.length - _maxTokensPerUser)
          : tokens;

      await userRef.update(<String, dynamic>{
        'fcmTokens': capped,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // L'enregistrement du jeton FCM ne doit jamais bloquer l'accès à l'application.
    }
  }

  @override
  Future<void> unregisterDeviceFcmToken({
    required String uid,
    required String token,
  }) async {
    final String cleaned = token.trim();
    if (cleaned.isEmpty) {
      return;
    }
    try {
      final DocumentReference<Map<String, dynamic>> userRef = _firestore
          .collection(FirestoreCollections.users)
          .doc(uid);
      final DocumentSnapshot<Map<String, dynamic>> snap = await userRef.get();
      if (!snap.exists) {
        return;
      }
      final List<dynamic> rawTokens =
          (snap.data()?['fcmTokens'] as List<dynamic>?) ?? const <dynamic>[];
      final List<String> remaining = rawTokens
          .whereType<String>()
          .where((String t) => t != cleaned && t.trim().isNotEmpty)
          .toList(growable: false);

      await userRef.update(<String, dynamic>{
        'fcmTokens': remaining,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // La suppression best-effort du jeton ne doit jamais bloquer la déconnexion.
    }
  }
}

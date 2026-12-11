import { FieldValue, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { logger } from 'firebase-functions';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { assertActiveAdmin } from './auth_guard';
import { COLLECTIONS, NotificationType } from './config';
import {
  assertRecord,
  assertValidId,
  normalizeOptionalString,
} from './validators';

export interface SendNotificationInput {
  userId: string;
  title: string;
  body: string;
  type: NotificationType;
  relatedPaymentId?: string | null;
  relatedTuitionFeeId?: string | null;
  relatedInstallmentPlanId?: string | null;
  relatedInstallmentId?: string | null;
}

export interface SendPushInput {
  userId: string;
  notificationId: string;
  title: string;
  body: string;
  type: NotificationType;
  relatedPaymentId?: string | null;
  relatedTuitionFeeId?: string | null;
  relatedInstallmentPlanId?: string | null;
  relatedInstallmentId?: string | null;
}

export function formatCentsEuroFr(cents: number): string {
  const abs = Math.abs(cents);
  const euros = Math.floor(abs / 100)
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
  const rem = (abs % 100).toString().padStart(2, '0');
  return `${cents < 0 ? '-' : ''}${euros},${rem} €`;
}

/**
 * Envoie une notification push FCM vers les jetons actifs de l'utilisateur
 * et nettoie automatiquement les jetons expirés/invalides.
 * Ne lève jamais d'exception.
 */
export async function sendPushToUserTokens(
  input: SendPushInput,
): Promise<void> {
  // En émulateur local, aucun appel réseau FCM externe n'est effectué.
  if (process.env.FUNCTIONS_EMULATOR === 'true') {
    return;
  }

  const db = getFirestore();
  try {
    const userSnap = await db
      .collection(COLLECTIONS.users)
      .doc(input.userId)
      .get();
    const userData = userSnap.data();
    if (!userData || userData.isActive !== true) {
      return;
    }

    const rawTokens = userData.fcmTokens;
    const tokens: string[] = Array.isArray(rawTokens)
      ? rawTokens.filter(
          (t): t is string => typeof t === 'string' && t.trim().length > 0,
        )
      : [];

    if (tokens.length === 0) {
      return;
    }

    const response = await getMessaging().sendEachForMulticast({
      tokens,
      notification: {
        title: input.title,
        body: input.body,
      },
      android: {
        priority: 'high',
        notification: {
          channelId: 'scolapay_payments',
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
          },
        },
      },
      data: {
        notificationId: input.notificationId,
        type: input.type,
        relatedPaymentId: input.relatedPaymentId ?? '',
        relatedTuitionFeeId: input.relatedTuitionFeeId ?? '',
        relatedInstallmentPlanId: input.relatedInstallmentPlanId ?? '',
        relatedInstallmentId: input.relatedInstallmentId ?? '',
      },
    });

    const invalidTokens: string[] = [];
    response.responses.forEach((res, idx) => {
      if (!res.success) {
        const code = res.error?.code;
        if (
          code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token'
        ) {
          invalidTokens.push(tokens[idx]);
        }
      }
    });

    if (invalidTokens.length > 0) {
      await db
        .collection(COLLECTIONS.users)
        .doc(input.userId)
        .update({
          fcmTokens: FieldValue.arrayRemove(...invalidTokens),
          updatedAt: FieldValue.serverTimestamp(),
        });
    }
  } catch (pushErr: unknown) {
    logger.warn('sendPushToUserTokens: échec envoi push FCM', {
      userId: input.userId,
      notificationId: input.notificationId,
      pushErr,
    });
  }
}

/**
 * Crée une notification in-app dans `notifications/{id}` puis tente l'envoi push FCM
 * vers les jetons actifs de l'utilisateur (avec nettoyage des jetons expirés).
 * Ne lève jamais d'exception afin de ne pas perturber une transaction financière validée.
 */
export async function sendUserNotification(
  input: SendNotificationInput,
): Promise<string | null> {
  const db = getFirestore();
  const title = input.title.trim().slice(0, 150);
  const body = input.body.trim().slice(0, 500);

  let notificationId: string;
  try {
    const docRef = db.collection(COLLECTIONS.notifications).doc();
    await docRef.set({
      userId: input.userId,
      title,
      body,
      type: input.type,
      relatedPaymentId: input.relatedPaymentId ?? null,
      relatedTuitionFeeId: input.relatedTuitionFeeId ?? null,
      relatedInstallmentPlanId: input.relatedInstallmentPlanId ?? null,
      relatedInstallmentId: input.relatedInstallmentId ?? null,
      isRead: false,
      readAt: null,
      createdAt: FieldValue.serverTimestamp(),
    });
    notificationId = docRef.id;
  } catch (err: unknown) {
    logger.error('sendUserNotification: échec écriture Firestore', {
      userId: input.userId,
      type: input.type,
      err,
    });
    return null;
  }

  await sendPushToUserTokens({
    userId: input.userId,
    notificationId,
    title,
    body,
    type: input.type,
    relatedPaymentId: input.relatedPaymentId ?? null,
    relatedTuitionFeeId: input.relatedTuitionFeeId ?? null,
    relatedInstallmentPlanId: input.relatedInstallmentPlanId ?? null,
    relatedInstallmentId: input.relatedInstallmentId ?? null,
  });

  return notificationId;
}

/**
 * Permet à un administrateur actif d'envoyer un rappel de paiement à l'étudiant
 * concerné par un frais actif non soldé.
 */
export const sendPaymentReminder = onCall(async (request) => {
  await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const tuitionFeeId = assertValidId(payload.tuitionFeeId, 'tuitionFeeId');
  const customMessage = normalizeOptionalString(
    payload.message,
    'message',
    400,
  );

  const db = getFirestore();
  const feeSnap = await db
    .collection(COLLECTIONS.tuitionFees)
    .doc(tuitionFeeId)
    .get();

  if (!feeSnap.exists) {
    throw new HttpsError('not-found', 'Frais de scolarité introuvable.');
  }

  const feeData = feeSnap.data()!;
  if (feeData.isArchived === true) {
    throw new HttpsError(
      'failed-precondition',
      'Impossible d’envoyer un rappel pour un frais archivé.',
    );
  }

  const totalAmountCents = feeData.totalAmountCents as number;
  const paidAmountCents = feeData.paidAmountCents as number;
  const remainingAmountCents = totalAmountCents - paidAmountCents;

  if (remainingAmountCents <= 0) {
    throw new HttpsError(
      'failed-precondition',
      'Ce frais de scolarité est déjà intégralement soldé.',
    );
  }

  const studentUserId = feeData.studentUserId as string;
  const label = feeData.label as string;
  const dueDate =
    feeData.dueDate instanceof Timestamp ? feeData.dueDate.toDate() : null;
  const dueStr = dueDate
    ? `${dueDate.getUTCDate().toString().padStart(2, '0')}/${(dueDate.getUTCMonth() + 1).toString().padStart(2, '0')}/${dueDate.getUTCFullYear()}`
    : '';

  const defaultBody = `Rappel pour « ${label} » : il reste ${formatCentsEuroFr(remainingAmountCents)} à régler${dueStr ? ` (échéance : ${dueStr})` : ''}.`;

  const notificationId = await sendUserNotification({
    userId: studentUserId,
    title: 'Rappel de frais de scolarité',
    body: customMessage ?? defaultBody,
    type: 'payment_reminder',
    relatedTuitionFeeId: tuitionFeeId,
    relatedPaymentId: null,
    relatedInstallmentPlanId:
      typeof feeData.activeInstallmentPlanId === 'string'
        ? feeData.activeInstallmentPlanId
        : null,
    relatedInstallmentId: null,
  });

  if (!notificationId) {
    throw new HttpsError(
      'internal',
      'Impossible d’enregistrer la notification de rappel.',
    );
  }

  return {
    notificationId,
    studentUserId,
    remainingAmountCents,
  };
});

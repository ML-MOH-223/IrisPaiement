import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { assertActiveAdmin } from './auth_guard';
import { COLLECTIONS } from './config';
import {
  assertBoolean,
  assertNonEmptyString,
  assertRecord,
  assertValidId,
} from './validators';

/**
 * Archive ou réactive un frais de scolarité dans une transaction Firestore atomique,
 * en écrivant systématiquement une entrée immuable dans `lifecycle_logs`.
 */
export const setTuitionFeeArchiveState = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const feeId = assertValidId(payload.feeId, 'feeId');
  const archive = assertBoolean(payload.archive, 'archive');
  const reason = assertNonEmptyString(payload.reason, 'reason', 300);

  const db = getFirestore();
  let newReactivationCount = 0;

  await db.runTransaction(async (tx) => {
    const feeRef = db.collection(COLLECTIONS.tuitionFees).doc(feeId);
    const feeSnap = await tx.get(feeRef);

    if (!feeSnap.exists) {
      throw new HttpsError('not-found', 'Frais de scolarité introuvable.');
    }

    const feeData = feeSnap.data()!;
    const currentlyArchived = feeData.isArchived === true;
    const currentReactivationCount =
      typeof feeData.reactivationCount === 'number'
        ? feeData.reactivationCount
        : 0;

    if (currentlyArchived === archive) {
      throw new HttpsError(
        'failed-precondition',
        archive
          ? 'Ce frais de scolarité est déjà archivé.'
          : 'Ce frais de scolarité est déjà actif.',
      );
    }

    const now = FieldValue.serverTimestamp();
    if (archive) {
      if (
        typeof feeData.activeInstallmentPlanId === 'string' &&
        feeData.activeInstallmentPlanId.length > 0
      ) {
        throw new HttpsError(
          'failed-precondition',
          'Impossible d’archiver un frais disposant d’un échéancier actif ou suspendu. Clôturez d’abord l’échéancier.',
        );
      }
      newReactivationCount = currentReactivationCount;
      tx.update(feeRef, {
        isArchived: true,
        archivedAt: now,
        archivedBy: adminCtx.uid,
        archiveReason: reason,
        updatedAt: now,
      });
    } else {
      newReactivationCount = currentReactivationCount + 1;
      tx.update(feeRef, {
        isArchived: false,
        reactivatedAt: now,
        reactivatedBy: adminCtx.uid,
        reactivationReason: reason,
        reactivationCount: newReactivationCount,
        updatedAt: now,
      });
    }

    const logRef = feeRef.collection(COLLECTIONS.lifecycleLogs).doc();
    tx.set(logRef, {
      action: archive ? 'archived' : 'reactivated',
      performedBy: adminCtx.uid,
      performedAt: now,
      reason,
      previousIsArchived: currentlyArchived,
      newIsArchived: archive,
    });
  });

  return {
    feeId,
    isArchived: archive,
    reactivationCount: newReactivationCount,
  };
});

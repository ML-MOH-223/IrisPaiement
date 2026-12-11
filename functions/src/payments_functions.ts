import { FieldValue, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { logger } from 'firebase-functions';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { assertActiveAdmin } from './auth_guard';
import {
  COLLECTIONS,
  CURRENCY,
  InstallmentPlanStatus,
  InstallmentStatus,
  PaymentMethod,
  ReceiptStatus,
} from './config';
import {
  formatCentsEuroFr,
  sendUserNotification,
} from './notifications_service';
import { generateReceiptPdfBytes } from './pdf_receipt';
import {
  assertNonEmptyString,
  assertPaymentMethod,
  assertPositiveCents,
  assertRecord,
  assertTimestampMillis,
  assertValidId,
  formatDateKeyFr,
  normalizeOptionalId,
  normalizeOptionalString,
} from './validators';

interface FinalizeReceiptContext {
  paymentId: string;
  receiptNumber: string;
  paymentReference: string;
  studentFullName: string;
  studentNumber: string;
  studentProgram: string | null;
  feeLabel: string;
  academicYear: string;
  amountCents: number;
  feeTotalAmountCents: number;
  feePaidAfterCents: number;
  paidAt: Date;
  method: PaymentMethod;
  recordedByName: string;
  pdfStoragePath: string;
  installmentPlanId: string | null;
  installmentId: string | null;
  installmentLabel: string | null;
  installmentRemainingAfterCents: number | null;
}

/**
 * Transition transactionnelle vers 'ready' après confirmation de présence du PDF dans Storage.
 * GARANTIE ANTI-RACE-CONDITION : si le paiement a été annulé entre-temps (`status != 'validated'`
 * ou `receipt.status == 'voided'`), refuse la transition et supprime le PDF uploadé en best-effort.
 */
async function commitReceiptReadyOrCleanup(
  paymentId: string,
  pdfStoragePath: string,
  incrementAttempt: boolean,
): Promise<ReceiptStatus> {
  const db = getFirestore();
  let finalStatus: ReceiptStatus = 'voided';

  await db.runTransaction(async (tx) => {
    const paymentRef = db.collection(COLLECTIONS.payments).doc(paymentId);
    const receiptRef = db.collection(COLLECTIONS.receipts).doc(paymentId);

    const [paymentSnap, receiptSnap] = await Promise.all([
      tx.get(paymentRef),
      tx.get(receiptRef),
    ]);

    if (!paymentSnap.exists || !receiptSnap.exists) {
      finalStatus = 'voided';
      return;
    }

    const paymentData = paymentSnap.data()!;
    const receiptData = receiptSnap.data()!;

    if (
      paymentData.status !== 'validated' ||
      receiptData.status === 'voided'
    ) {
      finalStatus = 'voided';
      return;
    }

    if (receiptData.status === 'ready') {
      finalStatus = 'ready';
      return;
    }

    const now = FieldValue.serverTimestamp();
    const currentAttempts =
      typeof receiptData.generationAttempts === 'number'
        ? receiptData.generationAttempts
        : 0;

    tx.update(receiptRef, {
      status: 'ready',
      generatedAt: now,
      lastError: null,
      generationAttempts: incrementAttempt
        ? currentAttempts + 1
        : Math.max(1, currentAttempts),
      updatedAt: now,
    });
    tx.update(paymentRef, {
      receiptStatus: 'ready',
      updatedAt: now,
    });
    finalStatus = 'ready';
  });

  if (finalStatus === 'voided') {
    try {
      await getStorage()
        .bucket()
        .file(pdfStoragePath)
        .delete({ ignoreNotFound: true });
    } catch (cleanupErr: unknown) {
      logger.warn(
        'commitReceiptReadyOrCleanup: impossible de supprimer le PDF d’un paiement annulé',
        { paymentId, pdfStoragePath, cleanupErr },
      );
    }
  }

  return finalStatus;
}

/**
 * Marque le reçu en échec (`failed`) uniquement si le paiement est encore validé (jamais sur `voided`).
 */
async function commitReceiptFailedIfStillValid(
  paymentId: string,
  errorMessage: string,
): Promise<ReceiptStatus> {
  const db = getFirestore();
  let finalStatus: ReceiptStatus = 'failed';

  await db.runTransaction(async (tx) => {
    const paymentRef = db.collection(COLLECTIONS.payments).doc(paymentId);
    const receiptRef = db.collection(COLLECTIONS.receipts).doc(paymentId);

    const [paymentSnap, receiptSnap] = await Promise.all([
      tx.get(paymentRef),
      tx.get(receiptRef),
    ]);

    if (!paymentSnap.exists || !receiptSnap.exists) {
      finalStatus = 'voided';
      return;
    }

    const paymentData = paymentSnap.data()!;
    const receiptData = receiptSnap.data()!;

    if (
      paymentData.status !== 'validated' ||
      receiptData.status === 'voided'
    ) {
      finalStatus = 'voided';
      return;
    }

    if (receiptData.status === 'ready') {
      finalStatus = 'ready';
      return;
    }

    const now = FieldValue.serverTimestamp();
    const currentAttempts =
      typeof receiptData.generationAttempts === 'number'
        ? receiptData.generationAttempts
        : 0;

    tx.update(receiptRef, {
      status: 'failed',
      generationAttempts: currentAttempts + 1,
      lastError: errorMessage.slice(0, 300),
      updatedAt: now,
    });
    tx.update(paymentRef, {
      receiptStatus: 'failed',
      updatedAt: now,
    });
    finalStatus = 'failed';
  });

  return finalStatus;
}

async function generateAndUploadReceiptPdf(
  ctx: FinalizeReceiptContext,
): Promise<ReceiptStatus> {
  try {
    const pdfBytes = await generateReceiptPdfBytes({
      receiptNumber: ctx.receiptNumber,
      paymentId: ctx.paymentId,
      paymentReference: ctx.paymentReference,
      studentFullName: ctx.studentFullName,
      studentNumber: ctx.studentNumber,
      studentProgram: ctx.studentProgram,
      feeLabel: ctx.feeLabel,
      academicYear: ctx.academicYear,
      amountCents: ctx.amountCents,
      feeTotalAmountCents: ctx.feeTotalAmountCents,
      feePaidAfterCents: ctx.feePaidAfterCents,
      paidAt: ctx.paidAt,
      issuedAt: new Date(),
      method: ctx.method,
      recordedByName: ctx.recordedByName,
      installmentLabel: ctx.installmentLabel,
    });

    await getStorage()
      .bucket()
      .file(ctx.pdfStoragePath)
      .save(Buffer.from(pdfBytes), {
        contentType: 'application/pdf',
        resumable: false,
        metadata: {
          cacheControl: 'private, max-age=3600',
        },
      });

    return await commitReceiptReadyOrCleanup(
      ctx.paymentId,
      ctx.pdfStoragePath,
      true,
    );
  } catch (err: unknown) {
    logger.error('generateAndUploadReceiptPdf: échec génération/envoi PDF', {
      paymentId: ctx.paymentId,
      err,
    });
    const message =
      err instanceof Error ? err.message : 'Erreur génération/envoi du PDF';
    return await commitReceiptFailedIfStillValid(ctx.paymentId, message);
  }
}

/**
 * Enregistre un paiement dans une transaction Firestore atomique avec idempotence stricte,
 * rattachement obligatoire à une échéance si un échéancier actif existe sur le frais,
 * puis génère et archive le reçu PDF de manière résiliente et protégée contre la concurrence.
 */
export const recordPayment = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const clientRequestId = assertValidId(
    payload.clientRequestId,
    'clientRequestId',
  );
  const tuitionFeeId = assertValidId(payload.tuitionFeeId, 'tuitionFeeId');
  const installmentId = normalizeOptionalId(
    payload.installmentId,
    'installmentId',
  );
  const amountCents = assertPositiveCents(payload.amountCents, 'amountCents');
  const paidAtMillis = assertTimestampMillis(
    payload.paidAtMillis,
    'paidAtMillis',
  );
  const method = assertPaymentMethod(payload.method, 'method');
  const reference = assertNonEmptyString(payload.reference, 'reference', 100);
  const notes = normalizeOptionalString(payload.notes, 'notes', 500);
  const paidAtTimestamp = Timestamp.fromMillis(paidAtMillis);

  const db = getFirestore();

  type TxResult =
    | {
        idempotentReplay: true;
        paymentId: string;
        receiptId: string;
        receiptStatus: ReceiptStatus;
      }
    | {
        idempotentReplay: false;
        finalizeCtx: FinalizeReceiptContext;
      };

  const txResult: TxResult = await db.runTransaction(async (tx) => {
    const paymentRef = db.collection(COLLECTIONS.payments).doc(clientRequestId);
    const receiptRef = db.collection(COLLECTIONS.receipts).doc(clientRequestId);
    const feeRef = db.collection(COLLECTIONS.tuitionFees).doc(tuitionFeeId);

    const existingPaymentSnap = await tx.get(paymentRef);

    // Contrôle d'idempotence strict : comparaison champ par champ (incluant installmentId)
    if (existingPaymentSnap.exists) {
      const existing = existingPaymentSnap.data()!;
      if (existing.status === 'cancelled') {
        throw new HttpsError(
          'failed-precondition',
          'Ce clientRequestId correspond à un paiement déjà annulé. Utilisez un nouvel identifiant pour un paiement correctif.',
        );
      }

      const existingPaidAtMillis =
        existing.paidAt instanceof Timestamp ? existing.paidAt.toMillis() : -1;
      const existingNotes =
        typeof existing.notes === 'string' ? existing.notes : null;
      const existingInstallmentId =
        typeof existing.installmentId === 'string'
          ? existing.installmentId
          : null;

      const matchesExactly =
        existing.tuitionFeeId === tuitionFeeId &&
        existingInstallmentId === installmentId &&
        existing.amountCents === amountCents &&
        existing.currency === CURRENCY &&
        existingPaidAtMillis === paidAtMillis &&
        existing.method === method &&
        existing.reference === reference &&
        existingNotes === notes;

      if (!matchesExactly) {
        throw new HttpsError(
          'already-exists',
          'Conflit d’idempotence : ce clientRequestId a déjà été utilisé avec des données de paiement différentes.',
        );
      }

      return {
        idempotentReplay: true,
        paymentId: clientRequestId,
        receiptId: clientRequestId,
        receiptStatus: (existing.receiptStatus as ReceiptStatus) ?? 'pending',
      };
    }

    const feeSnap = await tx.get(feeRef);
    if (!feeSnap.exists) {
      throw new HttpsError('not-found', 'Frais de scolarité introuvable.');
    }

    const feeData = feeSnap.data()!;
    if (feeData.isArchived === true) {
      throw new HttpsError(
        'failed-precondition',
        'Impossible d’enregistrer un paiement sur un frais de scolarité archivé.',
      );
    }

    const totalAmountCents = feeData.totalAmountCents as number;
    const currentPaidCents = feeData.paidAmountCents as number;
    const nextPaidCents = currentPaidCents + amountCents;

    const activePlanId =
      typeof feeData.activeInstallmentPlanId === 'string' &&
      feeData.activeInstallmentPlanId.length > 0
        ? feeData.activeInstallmentPlanId
        : null;

    if (activePlanId === null && installmentId !== null) {
      throw new HttpsError(
        'failed-precondition',
        'Ce frais de scolarité ne dispose pas d’un échéancier actif.',
      );
    }
    if (activePlanId !== null && installmentId === null) {
      throw new HttpsError(
        'failed-precondition',
        'Ce frais dispose d’un échéancier actif : vous devez rattacher le paiement à une échéance précise.',
      );
    }

    const studentId = feeData.studentId as string;
    const studentUserId = feeData.studentUserId as string;
    const studentRef = db.collection(COLLECTIONS.students).doc(studentId);
    const year = new Date(paidAtMillis).getUTCFullYear();
    const counterRef = db
      .collection(COLLECTIONS.systemSecurity)
      .doc(`receipt_counter_${year}`);

    const planRef = activePlanId
      ? db.collection(COLLECTIONS.installmentPlans).doc(activePlanId)
      : null;
    const installmentRef = installmentId
      ? db.collection(COLLECTIONS.installments).doc(installmentId)
      : null;

    const [studentSnap, counterSnap, planSnap, installmentSnap] =
      await Promise.all([
        tx.get(studentRef),
        tx.get(counterRef),
        planRef ? tx.get(planRef) : Promise.resolve(null),
        installmentRef ? tx.get(installmentRef) : Promise.resolve(null),
      ]);

    if (!studentSnap.exists) {
      throw new HttpsError('not-found', 'Fiche étudiant associée introuvable.');
    }
    const studentData = studentSnap.data()!;

    // Validation & préparation de la mise à jour d'échéancier
    let installmentLabelForReceipt: string | null = null;
    let installmentRemainingAfterCents: number | null = null;
    let nextInstPaidCents = 0;
    let nextInstStatus: InstallmentStatus = 'pending';
    let nextPlanPaidCents = 0;
    let nextPlanStatus: InstallmentPlanStatus = 'active';
    let planInstallmentsToComplete: FirebaseFirestore.QuerySnapshot | null =
      null;

    if (activePlanId && planRef && installmentRef) {
      if (!planSnap || !planSnap.exists) {
        throw new HttpsError('not-found', 'Échéancier associé introuvable.');
      }
      const planData = planSnap.data()!;
      const currentPlanStatus = planData.status as InstallmentPlanStatus;
      if (currentPlanStatus === 'suspended') {
        throw new HttpsError(
          'failed-precondition',
          'Cet échéancier est suspendu. Réactivez-le ou clôturez-le avant d’enregistrer un paiement.',
        );
      }
      if (currentPlanStatus !== 'active') {
        throw new HttpsError(
          'failed-precondition',
          'Impossible d’enregistrer un paiement sur un échéancier non actif.',
        );
      }

      if (!installmentSnap || !installmentSnap.exists) {
        throw new HttpsError('not-found', 'Échéance introuvable.');
      }
      const instData = installmentSnap.data()!;
      if (
        instData.planId !== activePlanId ||
        instData.tuitionFeeId !== tuitionFeeId
      ) {
        throw new HttpsError(
          'invalid-argument',
          'Cette échéance ne correspond pas au frais ou à l’échéancier actif sélectionné.',
        );
      }
      if (instData.status !== 'pending' && instData.status !== 'partial') {
        throw new HttpsError(
          'failed-precondition',
          'Cette échéance est déjà soldée ou remplacée.',
        );
      }

      const instAmountCents = instData.amountCents as number;
      const instCurrentPaidCents = instData.paidAmountCents as number;
      nextInstPaidCents = instCurrentPaidCents + amountCents;

      nextInstStatus =
        nextInstPaidCents >= instAmountCents ? 'paid' : 'partial';
      installmentRemainingAfterCents = Math.max(
        0,
        instAmountCents - nextInstPaidCents,
      );

      const dueFr =
        typeof instData.dueDateKey === 'string'
          ? ` (échéance du ${formatDateKeyFr(instData.dueDateKey)})`
          : '';
      installmentLabelForReceipt = `${(instData.label as string) ?? 'Échéance'}${dueFr}`;

      const planPlannedCents = planData.plannedAmountCents as number;
      const planCurrentPaidCents = planData.paidAmountCents as number;
      nextPlanPaidCents = planCurrentPaidCents + amountCents;
      nextPlanStatus =
        nextPlanPaidCents >= planPlannedCents ? 'completed' : 'active';

      if (nextPlanStatus === 'completed') {
        // Lecture obligatoire avant toute écriture dans la transaction Firestore
        planInstallmentsToComplete = await tx.get(
          db
            .collection(COLLECTIONS.installments)
            .where('planId', '==', activePlanId),
        );
      }
    }

    const lastNumber = counterSnap.exists
      ? ((counterSnap.data()?.lastNumber as number | undefined) ?? 0)
      : 0;
    const nextSeq = lastNumber + 1;
    const receiptNumber = `REC-${year}-${nextSeq.toString().padStart(6, '0')}`;
    const pdfStoragePath = `receipts/${studentUserId}/${clientRequestId}.pdf`;
    const now = FieldValue.serverTimestamp();

    tx.set(paymentRef, {
      studentId,
      studentUserId,
      tuitionFeeId,
      installmentPlanId: activePlanId,
      installmentId,
      amountCents,
      currency: CURRENCY,
      paidAt: paidAtTimestamp,
      method,
      reference,
      status: 'validated',
      notes,
      receiptId: clientRequestId,
      receiptStatus: 'pending',
      recordedBy: adminCtx.uid,
      cancelledAt: null,
      cancelledBy: null,
      cancellationReason: null,
      createdAt: now,
      updatedAt: now,
    });

    const feeUpdatePayload: Record<string, unknown> = {
      paidAmountCents: nextPaidCents,
      updatedAt: now,
    };
    if (activePlanId && nextPlanStatus === 'completed') {
      feeUpdatePayload.activeInstallmentPlanId = null;
    }
    tx.update(feeRef, feeUpdatePayload);

    if (activePlanId && planRef && installmentRef) {
      tx.update(installmentRef, {
        paidAmountCents: nextInstPaidCents,
        status: nextInstStatus,
        planStatus: nextPlanStatus,
        paidAt: nextInstStatus === 'paid' ? paidAtTimestamp : null,
        updatedAt: now,
      });

      tx.update(planRef, {
        paidAmountCents: nextPlanPaidCents,
        status: nextPlanStatus,
        updatedBy: adminCtx.uid,
        updatedAt: now,
      });

      if (planInstallmentsToComplete) {
        for (const docSnap of planInstallmentsToComplete.docs) {
          if (docSnap.id !== installmentId) {
            tx.update(docSnap.ref, {
              planStatus: 'completed' as InstallmentPlanStatus,
              updatedAt: now,
            });
          }
        }
      }
    }

    tx.set(receiptRef, {
      receiptNumber,
      paymentId: clientRequestId,
      paymentReference: reference,
      studentId,
      studentUserId,
      amountCents,
      currency: CURRENCY,
      status: 'pending',
      pdfStoragePath,
      pdfUrl: null,
      generationAttempts: 0,
      lastError: null,
      generatedAt: null,
      voidedAt: null,
      voidedBy: null,
      voidReason: null,
      issuedAt: now,
      issuedBy: adminCtx.uid,
      updatedAt: now,
    });

    tx.set(counterRef, {
      lastNumber: nextSeq,
      updatedAt: now,
    });

    return {
      idempotentReplay: false,
      finalizeCtx: {
        paymentId: clientRequestId,
        receiptNumber,
        paymentReference: reference,
        studentFullName: `${studentData.firstName} ${studentData.lastName}`.trim(),
        studentNumber: studentData.studentNumber as string,
        studentProgram:
          typeof studentData.program === 'string' ? studentData.program : null,
        feeLabel: feeData.label as string,
        academicYear: feeData.academicYear as string,
        amountCents,
        feeTotalAmountCents: totalAmountCents,
        feePaidAfterCents: nextPaidCents,
        paidAt: new Date(paidAtMillis),
        method,
        recordedByName: adminCtx.fullName,
        pdfStoragePath,
        installmentPlanId: activePlanId,
        installmentId,
        installmentLabel: installmentLabelForReceipt,
        installmentRemainingAfterCents,
      },
    };
  });

  if (txResult.idempotentReplay) {
    return txResult;
  }

  // Hors transaction : génération & upload PDF + finalisation transactionnelle anti-race
  const receiptStatus = await generateAndUploadReceiptPdf(txResult.finalizeCtx);

  // Notification in-app + FCM vers l'étudiant (confirmation de paiement validé)
  const studentUserIdForNotif =
    txResult.finalizeCtx.pdfStoragePath.split('/')[1];
  if (studentUserIdForNotif) {
    const ctx = txResult.finalizeCtx;
    const installmentDetail = ctx.installmentLabel
      ? ctx.installmentRemainingAfterCents === 0
        ? ` pour ${ctx.installmentLabel} (échéance soldée)`
        : ` pour ${ctx.installmentLabel} (reste ${formatCentsEuroFr(ctx.installmentRemainingAfterCents ?? 0)} sur cette échéance)`
      : '';

    await sendUserNotification({
      userId: studentUserIdForNotif,
      title: 'Paiement validé',
      body:
        receiptStatus === 'ready'
          ? `Votre paiement de ${formatCentsEuroFr(ctx.amountCents)} (réf. ${ctx.paymentReference})${installmentDetail} a été validé. Votre reçu ${ctx.receiptNumber} est disponible.`
          : `Votre paiement de ${formatCentsEuroFr(ctx.amountCents)} (réf. ${ctx.paymentReference})${installmentDetail} a été validé. Votre reçu est en cours de préparation.`,
      type: 'payment_recorded',
      relatedPaymentId: ctx.paymentId,
      relatedTuitionFeeId: tuitionFeeId,
      relatedInstallmentPlanId: ctx.installmentPlanId,
      relatedInstallmentId: ctx.installmentId,
    });
  }

  return {
    paymentId: txResult.finalizeCtx.paymentId,
    receiptId: txResult.finalizeCtx.paymentId,
    receiptNumber: txResult.finalizeCtx.receiptNumber,
    receiptStatus,
    idempotentReplay: false,
  };
});

/**
 * Annule un paiement validé dans une transaction atomique :
 * - payments/{id} -> status: 'cancelled', receiptStatus: 'voided'
 * - receipts/{id} -> status: 'voided'
 * - tuition_fees/{feeId} -> paidAmountCents -= amountCents
 * - si rattaché à une échéance : décrémente `installments` et `installment_plans`,
 *   et repasse automatiquement le plan de 'completed' à 'active' si nécessaire.
 * Puis supprime en best-effort le PDF de Storage.
 */
export const cancelPayment = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const paymentId = assertValidId(payload.paymentId, 'paymentId');
  const reason = assertNonEmptyString(payload.reason, 'reason', 300);

  const db = getFirestore();
  let pdfStoragePath: string | null = null;
  let cancelledStudentUserId: string | null = null;
  let cancelledTuitionFeeId: string | null = null;
  let cancelledPlanId: string | null = null;
  let cancelledInstallmentId: string | null = null;
  let cancelledAmountCents = 0;
  let cancelledReference = '';

  await db.runTransaction(async (tx) => {
    const paymentRef = db.collection(COLLECTIONS.payments).doc(paymentId);
    const receiptRef = db.collection(COLLECTIONS.receipts).doc(paymentId);

    const paymentSnap = await tx.get(paymentRef);
    if (!paymentSnap.exists) {
      throw new HttpsError('not-found', 'Paiement introuvable.');
    }

    const paymentData = paymentSnap.data()!;
    if (paymentData.status !== 'validated') {
      throw new HttpsError(
        'failed-precondition',
        'Ce paiement est déjà annulé.',
      );
    }

    const feeRef = db
      .collection(COLLECTIONS.tuitionFees)
      .doc(paymentData.tuitionFeeId as string);

    const linkedPlanId =
      typeof paymentData.installmentPlanId === 'string' &&
      paymentData.installmentPlanId.length > 0
        ? paymentData.installmentPlanId
        : null;
    const linkedInstallmentId =
      typeof paymentData.installmentId === 'string' &&
      paymentData.installmentId.length > 0
        ? paymentData.installmentId
        : null;

    const planRef = linkedPlanId
      ? db.collection(COLLECTIONS.installmentPlans).doc(linkedPlanId)
      : null;
    const instRef = linkedInstallmentId
      ? db.collection(COLLECTIONS.installments).doc(linkedInstallmentId)
      : null;

    const [feeSnap, receiptSnap, planSnap, instSnap] = await Promise.all([
      tx.get(feeRef),
      tx.get(receiptRef),
      planRef ? tx.get(planRef) : Promise.resolve(null),
      instRef ? tx.get(instRef) : Promise.resolve(null),
    ]);

    if (!feeSnap.exists) {
      throw new HttpsError('not-found', 'Frais de scolarité associé introuvable.');
    }

    const feeData = feeSnap.data()!;
    if (feeData.isArchived === true) {
      throw new HttpsError(
        'failed-precondition',
        'Veuillez réactiver le frais de scolarité (avec motif) avant d’annuler ce paiement.',
      );
    }

    const amountCents = paymentData.amountCents as number;
    cancelledStudentUserId = paymentData.studentUserId as string;
    cancelledTuitionFeeId = paymentData.tuitionFeeId as string;
    cancelledPlanId = linkedPlanId;
    cancelledInstallmentId = linkedInstallmentId;
    cancelledAmountCents = amountCents;
    cancelledReference = paymentData.reference as string;

    const currentPaidCents = feeData.paidAmountCents as number;
    const nextPaidCents = currentPaidCents - amountCents;
    if (nextPaidCents < 0) {
      throw new HttpsError(
        'failed-precondition',
        'Incohérence détectée : le cumul payé ne peut pas devenir négatif.',
      );
    }

    // Si le plan était 'completed', lire ses échéances avant d'écrire pour le réactiver atomiquement
    let planInstallmentsToReopen: FirebaseFirestore.QuerySnapshot | null = null;
    let nextPlanStatus: InstallmentPlanStatus | null = null;
    let nextPlanPaid = 0;

    if (planSnap && planSnap.exists) {
      const planData = planSnap.data()!;
      const curPlanPaid = (planData.paidAmountCents as number) ?? 0;
      nextPlanPaid = curPlanPaid - amountCents;
      if (nextPlanPaid < 0) {
        throw new HttpsError(
          'failed-precondition',
          'Incohérence détectée : le cumul payé de l’échéancier deviendrait négatif.',
        );
      }
      const curPlanStatus = planData.status as InstallmentPlanStatus;
      if (
        curPlanStatus === 'completed' &&
        nextPlanPaid < ((planData.plannedAmountCents as number) ?? 0)
      ) {
        nextPlanStatus = 'active';
        planInstallmentsToReopen = await tx.get(
          db
            .collection(COLLECTIONS.installments)
            .where('planId', '==', linkedPlanId),
        );
      } else {
        nextPlanStatus = curPlanStatus;
      }
    }

    const now = FieldValue.serverTimestamp();
    tx.update(paymentRef, {
      status: 'cancelled',
      receiptStatus: 'voided',
      cancelledAt: now,
      cancelledBy: adminCtx.uid,
      cancellationReason: reason,
      updatedAt: now,
    });

    const feeCancelUpdate: Record<string, unknown> = {
      paidAmountCents: nextPaidCents,
      updatedAt: now,
    };
    if (
      planInstallmentsToReopen !== null &&
      linkedPlanId !== null &&
      (feeData.activeInstallmentPlanId === null ||
        feeData.activeInstallmentPlanId === undefined)
    ) {
      feeCancelUpdate.activeInstallmentPlanId = linkedPlanId;
    }
    tx.update(feeRef, feeCancelUpdate);

    if (instRef && instSnap && instSnap.exists) {
      const instData = instSnap.data()!;
      const curInstPaid = (instData.paidAmountCents as number) ?? 0;
      const nextInstPaid = curInstPaid - amountCents;
      if (nextInstPaid < 0) {
        throw new HttpsError(
          'failed-precondition',
          'Incohérence détectée : le cumul payé de l’échéance deviendrait négatif.',
        );
      }
      const instAmountCents = (instData.amountCents as number) ?? 0;
      const curInstStatus = instData.status as InstallmentStatus;
      const nextInstStatus: InstallmentStatus =
        curInstStatus === 'superseded'
          ? 'superseded'
          : nextInstPaid === 0
            ? 'pending'
            : nextInstPaid >= instAmountCents
              ? 'paid'
              : 'partial';

      tx.update(instRef, {
        paidAmountCents: nextInstPaid,
        status: nextInstStatus,
        planStatus: nextPlanStatus ?? instData.planStatus,
        paidAt: nextInstStatus === 'paid' ? (instData.paidAt ?? now) : null,
        updatedAt: now,
      });
    }

    if (planRef && planSnap && planSnap.exists && nextPlanStatus !== null) {
      tx.update(planRef, {
        paidAmountCents: nextPlanPaid,
        status: nextPlanStatus,
        updatedBy: adminCtx.uid,
        updatedAt: now,
      });

      if (planInstallmentsToReopen) {
        for (const docSnap of planInstallmentsToReopen.docs) {
          if (docSnap.id !== linkedInstallmentId) {
            tx.update(docSnap.ref, {
              planStatus: 'active' as InstallmentPlanStatus,
              updatedAt: now,
            });
          }
        }
      }
    }

    if (receiptSnap.exists) {
      pdfStoragePath =
        (receiptSnap.data()?.pdfStoragePath as string | undefined) ?? null;
      tx.update(receiptRef, {
        status: 'voided',
        voidedAt: now,
        voidedBy: adminCtx.uid,
        voidReason: reason,
        updatedAt: now,
      });
    }
  });

  if (pdfStoragePath) {
    try {
      await getStorage()
        .bucket()
        .file(pdfStoragePath)
        .delete({ ignoreNotFound: true });
    } catch (err: unknown) {
      logger.warn(
        'cancelPayment: impossible de supprimer le PDF annulé dans Storage',
        { paymentId, pdfStoragePath, err },
      );
    }
  }

  if (cancelledStudentUserId) {
    await sendUserNotification({
      userId: cancelledStudentUserId,
      title: 'Paiement annulé',
      body: `Le paiement de ${formatCentsEuroFr(cancelledAmountCents)} (réf. ${cancelledReference}) a été annulé par l’administration.`,
      type: 'payment_cancelled',
      relatedPaymentId: paymentId,
      relatedTuitionFeeId: cancelledTuitionFeeId,
      relatedInstallmentPlanId: cancelledPlanId,
      relatedInstallmentId: cancelledInstallmentId,
    });
  }

  return {
    paymentId,
    status: 'cancelled',
    receiptStatus: 'voided',
  };
});

/**
 * Reprise idempotente de génération d'un reçu PDF sans jamais créer un 2e paiement
 * ni un 2e reçu. Vérifie d'abord la présence dans Storage et finalise en transaction.
 */
export const retryReceiptGeneration = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);
  const paymentId = assertValidId(payload.paymentId, 'paymentId');

  const db = getFirestore();
  const [paymentSnap, receiptSnap] = await Promise.all([
    db.collection(COLLECTIONS.payments).doc(paymentId).get(),
    db.collection(COLLECTIONS.receipts).doc(paymentId).get(),
  ]);

  if (!paymentSnap.exists || !receiptSnap.exists) {
    throw new HttpsError('not-found', 'Paiement ou reçu introuvable.');
  }

  const paymentData = paymentSnap.data()!;
  const receiptData = receiptSnap.data()!;

  if (
    paymentData.status !== 'validated' ||
    receiptData.status === 'voided'
  ) {
    throw new HttpsError(
      'failed-precondition',
      'Impossible de générer un reçu pour un paiement annulé.',
    );
  }

  if (receiptData.status === 'ready') {
    return {
      paymentId,
      receiptStatus: 'ready' as ReceiptStatus,
      alreadyReady: true,
    };
  }

  const pdfStoragePath = receiptData.pdfStoragePath as string;
  const linkedPlanId =
    typeof paymentData.installmentPlanId === 'string'
      ? paymentData.installmentPlanId
      : null;
  const linkedInstallmentId =
    typeof paymentData.installmentId === 'string'
      ? paymentData.installmentId
      : null;

  // Cas A : le PDF existe déjà dans Storage (seule la mise à jour Firestore avait échoué)
  try {
    const [existsInStorage] = await getStorage()
      .bucket()
      .file(pdfStoragePath)
      .exists();
    if (existsInStorage) {
      const status = await commitReceiptReadyOrCleanup(
        paymentId,
        pdfStoragePath,
        false,
      );
      if (status === 'ready') {
        await sendUserNotification({
          userId: receiptData.studentUserId as string,
          title: 'Reçu PDF disponible',
          body: `Votre reçu officiel ${receiptData.receiptNumber as string} (${formatCentsEuroFr(paymentData.amountCents as number)}) est maintenant disponible au téléchargement.`,
          type: 'receipt_ready',
          relatedPaymentId: paymentId,
          relatedTuitionFeeId: paymentData.tuitionFeeId as string,
          relatedInstallmentPlanId: linkedPlanId,
          relatedInstallmentId: linkedInstallmentId,
        });
      }
      return {
        paymentId,
        receiptStatus: status,
        alreadyReady: false,
      };
    }
  } catch (checkErr: unknown) {
    logger.warn(
      'retryReceiptGeneration: échec vérification Storage, régénération complète',
      { paymentId, checkErr },
    );
  }

  // Cas B : régénération complète avec le même receiptNumber et le même pdfStoragePath
  const recordedByUid =
    typeof paymentData.recordedBy === 'string' &&
    paymentData.recordedBy.length > 0
      ? paymentData.recordedBy
      : null;

  const [feeSnap, studentSnap, instSnap, recorderSnap] = await Promise.all([
    db
      .collection(COLLECTIONS.tuitionFees)
      .doc(paymentData.tuitionFeeId as string)
      .get(),
    db
      .collection(COLLECTIONS.students)
      .doc(paymentData.studentId as string)
      .get(),
    linkedInstallmentId
      ? db.collection(COLLECTIONS.installments).doc(linkedInstallmentId).get()
      : Promise.resolve(null),
    recordedByUid
      ? db.collection(COLLECTIONS.users).doc(recordedByUid).get()
      : Promise.resolve(null),
  ]);

  if (!feeSnap.exists || !studentSnap.exists) {
    throw new HttpsError(
      'not-found',
      'Données frais ou étudiant introuvables pour la régénération.',
    );
  }

  const feeData = feeSnap.data()!;
  const studentData = studentSnap.data()!;
  const originalRecorderName =
    recorderSnap &&
    recorderSnap.exists &&
    typeof recorderSnap.data()?.fullName === 'string' &&
    (recorderSnap.data()?.fullName as string).trim().length > 0
      ? (recorderSnap.data()?.fullName as string).trim()
      : adminCtx.fullName;

  let installmentLabel: string | null = null;
  if (instSnap && instSnap.exists) {
    const instData = instSnap.data()!;
    const dueFr =
      typeof instData.dueDateKey === 'string'
        ? ` (échéance du ${formatDateKeyFr(instData.dueDateKey)})`
        : '';
    installmentLabel = `${(instData.label as string) ?? 'Échéance'}${dueFr}`;
  }

  const paidAt =
    paymentData.paidAt instanceof Timestamp
      ? paymentData.paidAt.toDate()
      : new Date();

  const status = await generateAndUploadReceiptPdf({
    paymentId,
    receiptNumber: receiptData.receiptNumber as string,
    paymentReference: paymentData.reference as string,
    studentFullName: `${studentData.firstName} ${studentData.lastName}`.trim(),
    studentNumber: studentData.studentNumber as string,
    studentProgram:
      typeof studentData.program === 'string' ? studentData.program : null,
    feeLabel: feeData.label as string,
    academicYear: feeData.academicYear as string,
    amountCents: paymentData.amountCents as number,
    feeTotalAmountCents: feeData.totalAmountCents as number,
    feePaidAfterCents: feeData.paidAmountCents as number,
    paidAt,
    method: paymentData.method as PaymentMethod,
    recordedByName: originalRecorderName,
    pdfStoragePath,
    installmentPlanId: linkedPlanId,
    installmentId: linkedInstallmentId,
    installmentLabel,
    installmentRemainingAfterCents: null,
  });

  if (status === 'ready') {
    await sendUserNotification({
      userId: receiptData.studentUserId as string,
      title: 'Reçu PDF disponible',
      body: `Votre reçu officiel ${receiptData.receiptNumber as string} (${formatCentsEuroFr(paymentData.amountCents as number)}) est maintenant disponible au téléchargement.`,
      type: 'receipt_ready',
      relatedPaymentId: paymentId,
      relatedTuitionFeeId: paymentData.tuitionFeeId as string,
      relatedInstallmentPlanId: linkedPlanId,
      relatedInstallmentId: linkedInstallmentId,
    });
  }

  return {
    paymentId,
    receiptStatus: status,
    alreadyReady: false,
  };
});

import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { assertActiveAdmin } from './auth_guard';
import {
  COLLECTIONS,
  CURRENCY,
  InstallmentAuthorizationStatus,
  InstallmentPlanStatus,
  InstallmentStatus,
  MAX_INSTALLMENTS_PER_PLAN,
  MIN_INSTALLMENTS_ON_CREATE,
} from './config';
import {
  formatCentsEuroFr,
  sendUserNotification,
} from './notifications_service';
import {
  assertDateKey,
  assertIntInRange,
  assertNonEmptyString,
  assertPositiveCents,
  assertRecord,
  assertValidId,
  dateKeyToTimestamp,
  normalizeOptionalId,
  normalizeOptionalString,
} from './validators';

interface InstallmentInputItem {
  id: string | null;
  label: string | null;
  amountCents: number;
  dueDateKey: string;
}

function parseInstallmentsArray(
  raw: unknown,
  minCount: number,
  maxCount: number,
): InstallmentInputItem[] {
  if (!Array.isArray(raw)) {
    throw new HttpsError(
      'invalid-argument',
      'La liste des échéances doit être un tableau.',
    );
  }
  if (raw.length < minCount || raw.length > maxCount) {
    throw new HttpsError(
      'invalid-argument',
      `Un échéancier doit contenir entre ${minCount} et ${maxCount} échéances.`,
    );
  }

  const seenIds = new Set<string>();
  const parsed: InstallmentInputItem[] = [];

  for (let i = 0; i < raw.length; i++) {
    const item = assertRecord(raw[i], `Échéance #${i + 1}`);
    const id = normalizeOptionalId(item.id, `installments[${i}].id`);
    if (id !== null) {
      if (seenIds.has(id)) {
        throw new HttpsError(
          'invalid-argument',
          `Identifiant d’échéance dupliqué : ${id}.`,
        );
      }
      seenIds.add(id);
    }
    const label = normalizeOptionalString(
      item.label,
      `installments[${i}].label`,
      120,
    );
    const amountCents = assertPositiveCents(
      item.amountCents,
      `installments[${i}].amountCents`,
    );
    const dueDateKey = assertDateKey(
      item.dueDateKey,
      `installments[${i}].dueDateKey`,
    );

    parsed.push({ id, label, amountCents, dueDateKey });
  }

  return parsed;
}

/**
 * Autorise ou refuse l'accès au paiement en plusieurs échéances pour un étudiant.
 * Toute décision est historisée dans `students/{studentId}/authorization_logs`.
 */
export const setStudentInstallmentAuthorization = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const studentId = assertValidId(payload.studentId, 'studentId');
  const rawStatus = payload.status;
  if (rawStatus !== 'authorized' && rawStatus !== 'refused') {
    throw new HttpsError(
      'invalid-argument',
      "Le champ status doit être 'authorized' ou 'refused'.",
    );
  }
  const nextStatus: InstallmentAuthorizationStatus = rawStatus;
  const reason = assertNonEmptyString(payload.reason, 'reason', 300);

  const db = getFirestore();
  let studentUserId = '';

  await db.runTransaction(async (tx) => {
    const studentRef = db.collection(COLLECTIONS.students).doc(studentId);
    const studentSnap = await tx.get(studentRef);
    if (!studentSnap.exists) {
      throw new HttpsError('not-found', 'Fiche étudiant introuvable.');
    }

    const studentData = studentSnap.data()!;
    studentUserId = studentData.userId as string;
    const previousStatus =
      (studentData.installmentAuthorizationStatus as
        | InstallmentAuthorizationStatus
        | undefined) ?? 'not_authorized';

    const now = FieldValue.serverTimestamp();
    tx.update(studentRef, {
      installmentAuthorizationStatus: nextStatus,
      installmentAuthUpdatedAt: now,
      installmentAuthUpdatedBy: adminCtx.uid,
      installmentAuthReason: reason,
      updatedAt: now,
    });

    const logRef = studentRef.collection(COLLECTIONS.authorizationLogs).doc();
    tx.set(logRef, {
      previousStatus,
      newStatus: nextStatus,
      performedBy: adminCtx.uid,
      performedAt: now,
      reason,
    });
  });

  if (studentUserId) {
    await sendUserNotification({
      userId: studentUserId,
      title:
        nextStatus === 'authorized'
          ? 'Paiement en plusieurs échéances autorisé'
          : 'Demande d’échéancier mise à jour',
      body:
        nextStatus === 'authorized'
          ? 'L’administration a autorisé le règlement de vos frais en plusieurs échéances.'
          : 'L’autorisation de paiement en plusieurs échéances n’est pas accordée par l’administration.',
      type: 'installment_plan_updated',
    });
  }

  return {
    studentId,
    status: nextStatus,
  };
});

/**
 * Crée un échéancier actif sur un frais de scolarité précis (`tuitionFeeId`)
 * dans une transaction Firestore atomique, avec historique d'audit complet.
 */
export const createInstallmentPlan = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const tuitionFeeId = assertValidId(payload.tuitionFeeId, 'tuitionFeeId');
  const notes = normalizeOptionalString(payload.notes, 'notes', 500);
  const reason =
    normalizeOptionalString(payload.reason, 'reason', 300) ??
    'Création initiale de l’échéancier';
  const items = parseInstallmentsArray(
    payload.installments,
    MIN_INSTALLMENTS_ON_CREATE,
    MAX_INSTALLMENTS_PER_PLAN,
  );

  // Vérification de l'ordre chronologique des dates limites
  for (let i = 1; i < items.length; i++) {
    if (items[i].dueDateKey < items[i - 1].dueDateKey) {
      throw new HttpsError(
        'invalid-argument',
        `La date limite de l’échéance #${i + 1} ne peut pas être antérieure à l’échéance #${i}.`,
      );
    }
  }

  const sumInstallmentsCents = items.reduce(
    (acc, item) => acc + item.amountCents,
    0,
  );

  const db = getFirestore();
  const planRef = db.collection(COLLECTIONS.installmentPlans).doc();
  let studentUserId = '';
  let feeLabel = '';

  await db.runTransaction(async (tx) => {
    const feeRef = db.collection(COLLECTIONS.tuitionFees).doc(tuitionFeeId);
    const feeSnap = await tx.get(feeRef);
    if (!feeSnap.exists) {
      throw new HttpsError('not-found', 'Frais de scolarité introuvable.');
    }

    const feeData = feeSnap.data()!;
    if (feeData.isArchived === true) {
      throw new HttpsError(
        'failed-precondition',
        'Impossible de créer un échéancier sur un frais de scolarité archivé.',
      );
    }
    if (
      typeof feeData.activeInstallmentPlanId === 'string' &&
      feeData.activeInstallmentPlanId.length > 0
    ) {
      throw new HttpsError(
        'failed-precondition',
        'Ce frais de scolarité dispose déjà d’un échéancier actif ou suspendu.',
      );
    }

    const studentId = feeData.studentId as string;
    studentUserId = feeData.studentUserId as string;
    feeLabel = feeData.label as string;
    const academicYear = feeData.academicYear as string;
    const feeTotalAmountCents = feeData.totalAmountCents as number;
    const initialFeePaidAmountCents = feeData.paidAmountCents as number;
    const remainingToPlanCents = feeTotalAmountCents - initialFeePaidAmountCents;

    if (remainingToPlanCents <= 0) {
      throw new HttpsError(
        'failed-precondition',
        'Ce frais de scolarité est déjà intégralement soldé.',
      );
    }

    const studentRef = db.collection(COLLECTIONS.students).doc(studentId);
    const studentSnap = await tx.get(studentRef);
    if (!studentSnap.exists) {
      throw new HttpsError('not-found', 'Fiche étudiant associée introuvable.');
    }
    const studentData = studentSnap.data()!;
    if (studentData.installmentAuthorizationStatus !== 'authorized') {
      throw new HttpsError(
        'failed-precondition',
        'Cet étudiant n’est pas encore autorisé au paiement en plusieurs échéances par l’administration.',
      );
    }

    const now = FieldValue.serverTimestamp();
    const createdSnapshot: Array<{
      installmentId: string;
      sequenceNumber: number;
      label: string;
      amountCents: number;
      paidAmountCents: number;
      dueDateKey: string;
      status: InstallmentStatus;
    }> = [];

    tx.set(planRef, {
      studentId,
      studentUserId,
      tuitionFeeId,
      feeLabel,
      academicYear,
      currency: CURRENCY,
      feeTotalAmountCents,
      initialFeePaidAmountCents,
      plannedAmountCents: sumInstallmentsCents,
      paidAmountCents: 0,
      installmentsCount: items.length,
      status: 'active' as InstallmentPlanStatus,
      version: 1,
      notes,
      suspendedAt: null,
      suspendedBy: null,
      suspensionReason: null,
      closedAt: null,
      closedBy: null,
      closeReason: null,
      createdBy: adminCtx.uid,
      updatedBy: adminCtx.uid,
      createdAt: now,
      updatedAt: now,
    });

    items.forEach((item, idx) => {
      const instRef = db.collection(COLLECTIONS.installments).doc();
      const seq = idx + 1;
      const instLabel = item.label ?? `Échéance ${seq} / ${items.length}`;
      tx.set(instRef, {
        planId: planRef.id,
        studentId,
        studentUserId,
        tuitionFeeId,
        feeLabel,
        planStatus: 'active' as InstallmentPlanStatus,
        sequenceNumber: seq,
        label: instLabel,
        amountCents: item.amountCents,
        paidAmountCents: 0,
        currency: CURRENCY,
        dueDate: dateKeyToTimestamp(item.dueDateKey),
        dueDateKey: item.dueDateKey,
        status: 'pending' as InstallmentStatus,
        paidAt: null,
        supersededAt: null,
        supersededByVersion: null,
        createdAt: now,
        updatedAt: now,
      });

      createdSnapshot.push({
        installmentId: instRef.id,
        sequenceNumber: seq,
        label: instLabel,
        amountCents: item.amountCents,
        paidAmountCents: 0,
        dueDateKey: item.dueDateKey,
        status: 'pending',
      });
    });

    tx.update(feeRef, {
      activeInstallmentPlanId: planRef.id,
      updatedAt: now,
    });

    const historyRef = planRef
      .collection(COLLECTIONS.installmentPlanHistory)
      .doc();
    tx.set(historyRef, {
      action: 'created',
      version: 1,
      performedBy: adminCtx.uid,
      performedAt: now,
      reason,
      previousSnapshot: null,
      newSnapshot: {
        status: 'active',
        feeTotalAmountCents,
        plannedAmountCents: remainingToPlanCents,
        installments: createdSnapshot,
      },
    });
  });

  if (studentUserId) {
    await sendUserNotification({
      userId: studentUserId,
      title: 'Nouvel échéancier disponible',
      body: `Un échéancier de ${items.length} échéances (${formatCentsEuroFr(sumInstallmentsCents)}) a été mis en place pour « ${feeLabel} ».`,
      type: 'installment_plan_updated',
      relatedTuitionFeeId: tuitionFeeId,
      relatedInstallmentPlanId: planRef.id,
    });
  }

  return {
    planId: planRef.id,
    installmentsCount: items.length,
    plannedAmountCents: sumInstallmentsCents,
    version: 1,
  };
});

/**
 * Modifie un échéancier existant (montants, dates, nombre d'échéances, et optionnellement
 * le montant total du frais) dans une transaction atomique sans jamais altérer ni supprimer
 * l'historique financier déjà encaissé.
 */
export const updateInstallmentPlan = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const planId = assertValidId(payload.planId, 'planId');
  const expectedVersion = assertIntInRange(
    payload.expectedVersion,
    'expectedVersion',
    1,
    100_000,
  );
  const reason = assertNonEmptyString(payload.reason, 'reason', 300);
  const notes =
    payload.notes === undefined
      ? undefined
      : normalizeOptionalString(payload.notes, 'notes', 500);
  const requestedNewFeeTotalCents =
    payload.newFeeTotalAmountCents === undefined ||
    payload.newFeeTotalAmountCents === null
      ? null
      : assertPositiveCents(
          payload.newFeeTotalAmountCents,
          'newFeeTotalAmountCents',
        );

  const items = parseInstallmentsArray(
    payload.installments,
    1,
    MAX_INSTALLMENTS_PER_PLAN,
  );

  const db = getFirestore();
  let studentUserId = '';
  let tuitionFeeId = '';
  let feeLabel = '';
  let nextVersion = expectedVersion + 1;
  let finalStatus: InstallmentPlanStatus = 'active';
  let finalPlannedAmountCents = 0;

  await db.runTransaction(async (tx) => {
    const planRef = db.collection(COLLECTIONS.installmentPlans).doc(planId);
    const planSnap = await tx.get(planRef);
    if (!planSnap.exists) {
      throw new HttpsError('not-found', 'Échéancier introuvable.');
    }

    const planData = planSnap.data()!;
    const currentStatus = planData.status as InstallmentPlanStatus;
    if (currentStatus !== 'active' && currentStatus !== 'suspended') {
      throw new HttpsError(
        'failed-precondition',
        'Seul un échéancier actif ou suspendu peut être modifié.',
      );
    }

    const currentVersion = planData.version as number;
    if (currentVersion !== expectedVersion) {
      throw new HttpsError(
        'aborted',
        'L’échéancier a été modifié entre-temps par une autre opération. Rechargez la page avant de réessayer.',
      );
    }

    tuitionFeeId = planData.tuitionFeeId as string;
    studentUserId = planData.studentUserId as string;
    const studentId = planData.studentId as string;

    const feeRef = db.collection(COLLECTIONS.tuitionFees).doc(tuitionFeeId);
    const installmentsQuery = db
      .collection(COLLECTIONS.installments)
      .where('planId', '==', planId);

    const [feeSnap, existingInstSnap] = await Promise.all([
      tx.get(feeRef),
      tx.get(installmentsQuery),
    ]);

    if (!feeSnap.exists) {
      throw new HttpsError('not-found', 'Frais de scolarité associé introuvable.');
    }
    const feeData = feeSnap.data()!;
    if (feeData.isArchived === true) {
      throw new HttpsError(
        'failed-precondition',
        'Impossible de modifier l’échéancier d’un frais archivé.',
      );
    }
    feeLabel = feeData.label as string;

    const currentFeePaidCents = feeData.paidAmountCents as number;
    const planPaidAmountCents = planData.paidAmountCents as number;
    const targetFeeTotalCents =
      requestedNewFeeTotalCents ?? (feeData.totalAmountCents as number);

    if (targetFeeTotalCents < currentFeePaidCents) {
      throw new HttpsError(
        'failed-precondition',
        'Le montant total du frais ne peut pas être inférieur au cumul déjà payé.',
      );
    }

    // Index des échéances actives existantes (non superseded)
    const activeExistingById = new Map<
      string,
      {
        ref: FirebaseFirestore.DocumentReference;
        data: FirebaseFirestore.DocumentData;
      }
    >();
    const previousSnapshotInstallments: Array<Record<string, unknown>> = [];

    for (const docSnap of existingInstSnap.docs) {
      const data = docSnap.data();
      if (data.status !== 'superseded') {
        activeExistingById.set(docSnap.id, { ref: docSnap.ref, data });
        previousSnapshotInstallments.push({
          installmentId: docSnap.id,
          sequenceNumber: data.sequenceNumber,
          label: data.label,
          amountCents: data.amountCents,
          paidAmountCents: data.paidAmountCents,
          dueDateKey: data.dueDateKey,
          status: data.status,
        });
      }
    }
    previousSnapshotInstallments.sort(
      (a, b) => (a.sequenceNumber as number) - (b.sequenceNumber as number),
    );

    // Contrôle d'intégrité : aucune échéance payée ou partiellement payée ne peut être supprimée ou réduite sous paidAmountCents
    const keptExistingIds = new Set<string>();
    for (const item of items) {
      if (item.id !== null) {
        const existing = activeExistingById.get(item.id);
        if (!existing) {
          throw new HttpsError(
            'invalid-argument',
            `Échéance introuvable ou déjà archivée dans cet échéancier : ${item.id}.`,
          );
        }
        keptExistingIds.add(item.id);

        const existingPaid = existing.data.paidAmountCents as number;
        const existingAmount = existing.data.amountCents as number;
        const existingStatus = existing.data.status as InstallmentStatus;

        if (existingStatus === 'paid' && item.amountCents !== existingAmount) {
          throw new HttpsError(
            'failed-precondition',
            'Une échéance déjà soldée est verrouillée et son montant ne peut plus être modifié.',
          );
        }
        if (item.amountCents < existingPaid) {
          throw new HttpsError(
            'failed-precondition',
            `Le montant d’une échéance partiellement réglée ne peut pas être inférieur au cumul déjà payé (${formatCentsEuroFr(existingPaid)}).`,
          );
        }
      }
    }

    for (const [existingId, entry] of activeExistingById.entries()) {
      if (!keptExistingIds.has(existingId)) {
        const existingPaid = entry.data.paidAmountCents as number;
        if (existingPaid > 0 || entry.data.status !== 'pending') {
          throw new HttpsError(
            'failed-precondition',
            'Impossible de retirer une échéance ayant déjà reçu un paiement. Annulez d’abord le paiement ou ajustez les échéances restantes.',
          );
        }
      }
    }

    const sumNewAmounts = items.reduce((acc, item) => acc + item.amountCents, 0);
    if (sumNewAmounts < planPaidAmountCents) {
      throw new HttpsError(
        'invalid-argument',
        `Le total de l’échéancier (${formatCentsEuroFr(sumNewAmounts)}) ne peut pas être inférieur aux paiements déjà encaissés (${formatCentsEuroFr(planPaidAmountCents)}).`,
      );
    }

    nextVersion = currentVersion + 1;
    finalPlannedAmountCents = sumNewAmounts;
    finalStatus =
      planPaidAmountCents >= sumNewAmounts ? 'completed' : currentStatus;

    const now = FieldValue.serverTimestamp();
    const newSnapshotInstallments: Array<Record<string, unknown>> = [];

    // 1. Marque 'superseded' les échéances 'pending' retirées (aucune suppression physique)
    for (const [existingId, entry] of activeExistingById.entries()) {
      if (!keptExistingIds.has(existingId)) {
        tx.update(entry.ref, {
          status: 'superseded' as InstallmentStatus,
          planStatus: finalStatus,
          supersededAt: now,
          supersededByVersion: nextVersion,
          updatedAt: now,
        });
      }
    }

    // 2. Met à jour les échéances conservées et crée les nouvelles
    items.forEach((item, idx) => {
      const seq = idx + 1;
      const instLabel = item.label ?? `Échéance ${seq} / ${items.length}`;

      if (item.id !== null) {
        const existing = activeExistingById.get(item.id)!;
        const existingPaid = existing.data.paidAmountCents as number;
        const existingStatus = existing.data.status as InstallmentStatus;

        let nextInstStatus: InstallmentStatus;
        let nextPaidAt = existing.data.paidAt ?? null;
        if (existingPaid >= item.amountCents) {
          nextInstStatus = 'paid';
          if (nextPaidAt === null) {
            nextPaidAt = now;
          }
        } else if (existingPaid > 0) {
          nextInstStatus = 'partial';
          nextPaidAt = null;
        } else {
          nextInstStatus = 'pending';
          nextPaidAt = null;
        }

        // Ne modifie pas la date d'une échéance déjà soldée si l'admin n'a pas changé le montant
        const finalDueDateKey =
          existingStatus === 'paid'
            ? (existing.data.dueDateKey as string)
            : item.dueDateKey;

        tx.update(existing.ref, {
          sequenceNumber: seq,
          label: instLabel,
          amountCents: item.amountCents,
          dueDate: dateKeyToTimestamp(finalDueDateKey),
          dueDateKey: finalDueDateKey,
          status: nextInstStatus,
          planStatus: finalStatus,
          paidAt: nextPaidAt,
          updatedAt: now,
        });

        newSnapshotInstallments.push({
          installmentId: item.id,
          sequenceNumber: seq,
          label: instLabel,
          amountCents: item.amountCents,
          paidAmountCents: existingPaid,
          dueDateKey: finalDueDateKey,
          status: nextInstStatus,
        });
      } else {
        const newRef = db.collection(COLLECTIONS.installments).doc();
        tx.set(newRef, {
          planId,
          studentId,
          studentUserId,
          tuitionFeeId,
          feeLabel,
          planStatus: finalStatus,
          sequenceNumber: seq,
          label: instLabel,
          amountCents: item.amountCents,
          paidAmountCents: 0,
          currency: CURRENCY,
          dueDate: dateKeyToTimestamp(item.dueDateKey),
          dueDateKey: item.dueDateKey,
          status: 'pending' as InstallmentStatus,
          paidAt: null,
          supersededAt: null,
          supersededByVersion: null,
          createdAt: now,
          updatedAt: now,
        });

        newSnapshotInstallments.push({
          installmentId: newRef.id,
          sequenceNumber: seq,
          label: instLabel,
          amountCents: item.amountCents,
          paidAmountCents: 0,
          dueDateKey: item.dueDateKey,
          status: 'pending',
        });
      }
    });

    // 3. Met à jour le plan et éventuellement le montant total du frais
    const planUpdate: Record<string, unknown> = {
      feeTotalAmountCents: targetFeeTotalCents,
      plannedAmountCents: finalPlannedAmountCents,
      installmentsCount: items.length,
      status: finalStatus,
      version: nextVersion,
      updatedBy: adminCtx.uid,
      updatedAt: now,
    };
    if (notes !== undefined) {
      planUpdate.notes = notes;
    }
    tx.update(planRef, planUpdate);

    if (targetFeeTotalCents !== feeData.totalAmountCents) {
      tx.update(feeRef, {
        totalAmountCents: targetFeeTotalCents,
        updatedAt: now,
      });
    }

    // 4. Audit immuable avant/après
    const historyRef = planRef
      .collection(COLLECTIONS.installmentPlanHistory)
      .doc();
    tx.set(historyRef, {
      action: 'updated',
      version: nextVersion,
      performedBy: adminCtx.uid,
      performedAt: now,
      reason,
      previousSnapshot: {
        status: currentStatus,
        feeTotalAmountCents: feeData.totalAmountCents,
        plannedAmountCents: planData.plannedAmountCents,
        installments: previousSnapshotInstallments,
      },
      newSnapshot: {
        status: finalStatus,
        feeTotalAmountCents: targetFeeTotalCents,
        plannedAmountCents: finalPlannedAmountCents,
        installments: newSnapshotInstallments,
      },
    });
  });

  if (studentUserId) {
    await sendUserNotification({
      userId: studentUserId,
      title: 'Échéancier mis à jour',
      body: `L’administration a modifié votre échéancier pour « ${feeLabel} » (${items.length} échéance(s), total échelonné : ${formatCentsEuroFr(finalPlannedAmountCents)}).`,
      type: 'installment_plan_updated',
      relatedTuitionFeeId: tuitionFeeId,
      relatedInstallmentPlanId: planId,
    });
  }

  return {
    planId,
    version: nextVersion,
    status: finalStatus,
    installmentsCount: items.length,
    plannedAmountCents: finalPlannedAmountCents,
  };
});

/**
 * Suspend, réactive ou clôture définitivement un échéancier dans une transaction atomique,
 * en synchronisant `planStatus` sur toutes les échéances et en écrivant l'historique d'audit.
 */
export const setInstallmentPlanStatus = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const planId = assertValidId(payload.planId, 'planId');
  const action = payload.action;
  if (action !== 'suspend' && action !== 'resume' && action !== 'close') {
    throw new HttpsError(
      'invalid-argument',
      "Le champ action doit être 'suspend', 'resume' ou 'close'.",
    );
  }
  const reason = assertNonEmptyString(payload.reason, 'reason', 300);

  const db = getFirestore();
  let studentUserId = '';
  let tuitionFeeId = '';
  let feeLabel = '';
  let nextStatus: InstallmentPlanStatus = 'active';
  let nextVersion = 1;

  await db.runTransaction(async (tx) => {
    const planRef = db.collection(COLLECTIONS.installmentPlans).doc(planId);
    const planSnap = await tx.get(planRef);
    if (!planSnap.exists) {
      throw new HttpsError('not-found', 'Échéancier introuvable.');
    }

    const planData = planSnap.data()!;
    const currentStatus = planData.status as InstallmentPlanStatus;
    tuitionFeeId = planData.tuitionFeeId as string;
    studentUserId = planData.studentUserId as string;
    feeLabel = (planData.feeLabel as string | undefined) ?? 'Frais de scolarité';

    const feeRef = db.collection(COLLECTIONS.tuitionFees).doc(tuitionFeeId);
    const installmentsQuery = db
      .collection(COLLECTIONS.installments)
      .where('planId', '==', planId);

    const [feeSnap, instSnap] = await Promise.all([
      tx.get(feeRef),
      tx.get(installmentsQuery),
    ]);

    if (!feeSnap.exists) {
      throw new HttpsError('not-found', 'Frais de scolarité associé introuvable.');
    }
    const feeData = feeSnap.data()!;

    if (action === 'suspend') {
      if (currentStatus !== 'active') {
        throw new HttpsError(
          'failed-precondition',
          'Seul un échéancier actif peut être suspendu.',
        );
      }
      nextStatus = 'suspended';
    } else if (action === 'resume') {
      if (currentStatus !== 'suspended') {
        throw new HttpsError(
          'failed-precondition',
          'Seul un échéancier suspendu peut être réactivé.',
        );
      }
      if (feeData.isArchived === true) {
        throw new HttpsError(
          'failed-precondition',
          'Impossible de réactiver l’échéancier d’un frais archivé.',
        );
      }
      nextStatus = 'active';
    } else {
      if (currentStatus === 'closed') {
        throw new HttpsError(
          'failed-precondition',
          'Cet échéancier est déjà clôturé.',
        );
      }
      nextStatus = 'closed';
    }

    const now = FieldValue.serverTimestamp();
    nextVersion = (planData.version as number) + 1;

    const planUpdate: Record<string, unknown> = {
      status: nextStatus,
      version: nextVersion,
      updatedBy: adminCtx.uid,
      updatedAt: now,
    };

    if (action === 'suspend') {
      planUpdate.suspendedAt = now;
      planUpdate.suspendedBy = adminCtx.uid;
      planUpdate.suspensionReason = reason;
    } else if (action === 'close') {
      planUpdate.closedAt = now;
      planUpdate.closedBy = adminCtx.uid;
      planUpdate.closeReason = reason;
    }

    tx.update(planRef, planUpdate);

    for (const docSnap of instSnap.docs) {
      tx.update(docSnap.ref, {
        planStatus: nextStatus,
        updatedAt: now,
      });
    }

    if (action === 'close' && feeData.activeInstallmentPlanId === planId) {
      tx.update(feeRef, {
        activeInstallmentPlanId: null,
        updatedAt: now,
      });
    }

    const historyRef = planRef
      .collection(COLLECTIONS.installmentPlanHistory)
      .doc();
    tx.set(historyRef, {
      action,
      version: nextVersion,
      performedBy: adminCtx.uid,
      performedAt: now,
      reason,
      previousSnapshot: { status: currentStatus },
      newSnapshot: { status: nextStatus },
    });
  });

  if (studentUserId) {
    const [title, body] =
      action === 'suspend'
        ? [
            'Échéancier suspendu',
            `Votre échéancier pour « ${feeLabel} » a été temporairement suspendu par l’administration.`,
          ]
        : action === 'resume'
          ? [
              'Échéancier réactivé',
              `Votre échéancier pour « ${feeLabel} » est de nouveau actif.`,
            ]
          : [
              'Échéancier clôturé',
              `Votre échéancier pour « ${feeLabel} » a été clôturé par l’administration.`,
            ];

    await sendUserNotification({
      userId: studentUserId,
      title,
      body,
      type: 'installment_plan_updated',
      relatedTuitionFeeId: tuitionFeeId,
      relatedInstallmentPlanId: planId,
    });
  }

  return {
    planId,
    status: nextStatus,
    version: nextVersion,
  };
});

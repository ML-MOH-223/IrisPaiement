import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { assertActiveAdmin } from './auth_guard';
import {
  COLLECTIONS,
  NotificationType,
  REGION,
  SCHOOL_TIMEZONE,
} from './config';
import {
  formatCentsEuroFr,
  sendPushToUserTokens,
} from './notifications_service';
import {
  assertRecord,
  diffCalendarDays,
  formatDateKeyFr,
  getDateKeyInTimezone,
} from './validators';

const SIX_HOURS_MS = 6 * 60 * 60 * 1000;

interface ReminderDecision {
  milestone: string;
  notificationType: NotificationType;
  title: string;
  body: string;
}

export interface SweepSummary {
  todayKey: string;
  scannedCount: number;
  sentCount: number;
  skippedAlreadySentCount: number;
  skippedPaidOrInactiveCount: number;
  sentDetails: Array<{
    installmentId: string;
    milestone: string;
    notificationType: NotificationType;
    dispatchKey: string;
  }>;
}

/**
 * Règle métier automatique des alertes de paiement ScolaPay :
 * 1. Avant la fin du mois / date limite (3 alertes automatiques maximum) :
 *    - Alerte 1/3 : de J-10 à J-6 avant la date limite.
 *    - Alerte 2/3 : de J-5 à J-1 avant la date limite.
 *    - Alerte 3/3 : le jour J (date limite / fin du mois).
 * 2. Arrêt immédiat dès règlement : dès que le paiement est soldé (`remainingCents <= 0`
 *    ou `status === 'paid'`), toutes les alertes suivantes sont stoppées définitivement.
 * 3. Après les 3 alertes (échéance dépassée, toujours impayée) :
 *    - Alerte urgente automatique toutes les 6 heures (`overdue_6h_<slot>`) jusqu'au
 *      règlement complet du paiement.
 */
function evaluateReminderDecision(params: {
  todayKey: string;
  dueDateKey: string;
  referenceDate: Date;
  installmentLabel: string;
  feeLabel: string;
  remainingCents: number;
}): ReminderDecision | null {
  const diffDays = diffCalendarDays(params.todayKey, params.dueDateKey);
  const dueFr = formatDateKeyFr(params.dueDateKey);
  const amountFr = formatCentsEuroFr(params.remainingCents);

  // Alerte 1 / 3 : 10 à 6 jours avant la date limite / fin du mois
  if (diffDays <= 10 && diffDays >= 6) {
    return {
      milestone: 'pre_alert_1',
      notificationType: 'installment_upcoming',
      title: 'Alerte paiement (1/3) — Échéance proche',
      body: `${params.installmentLabel} (${params.feeLabel}) : veuillez régler ${amountFr} avant le ${dueFr}. Dès que votre paiement est validé, les alertes s’arrêteront automatiquement.`,
    };
  }

  // Alerte 2 / 3 : 5 à 1 jour(s) avant la date limite / fin du mois
  if (diffDays <= 5 && diffDays >= 1) {
    return {
      milestone: 'pre_alert_2',
      notificationType: 'installment_upcoming',
      title: `Alerte paiement (2/3) — Plus que ${diffDays} jour${diffDays > 1 ? 's' : ''}`,
      body: `${params.installmentLabel} (${params.feeLabel}) : il reste ${amountFr} à régler avant le ${dueFr}. Réglez avant l’échéance pour stopper les alertes.`,
    };
  }

  // Alerte 3 / 3 : jour de la date limite (dernier rappel avant relances 6h)
  if (diffDays === 0) {
    return {
      milestone: 'pre_alert_3',
      notificationType: 'installment_due_today',
      title: 'Dernière alerte (3/3) — Paiement attendu aujourd’hui',
      body: `${params.installmentLabel} (${params.feeLabel}) arrive à échéance aujourd’hui (${dueFr}). Montant à régler : ${amountFr}. Sans règlement, une alerte automatique sera envoyée toutes les 6 heures.`,
    };
  }

  // Après les 3 alertes (date dépassée et toujours impayé) : relance toutes les 6 heures
  if (diffDays < 0) {
    const sixHourSlot = Math.floor(
      params.referenceDate.getTime() / SIX_HOURS_MS,
    );
    return {
      milestone: `overdue_6h_${sixHourSlot}`,
      notificationType: 'installment_overdue',
      title: 'Alerte urgente (toutes les 6h) — Paiement en retard',
      body: `${params.installmentLabel} (${params.feeLabel}) reste impayée depuis le ${dueFr}. Solde à régler : ${amountFr}. Cette alerte se répète automatiquement toutes les 6 heures jusqu’au règlement.`,
    };
  }

  return null;
}

/**
 * Balayage sécurisé et idempotent des échéances actives non soldées.
 * - Si `filterStudentUserId` est renseigné, ne traite que les échéances de cet étudiant.
 * - N'écrit JAMAIS dans payments, tuition_fees, installment_plans ou installments.
 * - Utilise une transaction Firestore par échéance avec verrou déterministe dans
 *   `installment_notification_dispatches/{dispatchKey}` pour interdire tout doublon
 *   et arrêter immédiatement les alertes dès que le paiement est réglé.
 */
export async function runInstallmentRemindersSweep(
  referenceDate: Date = new Date(),
  filterStudentUserId?: string,
): Promise<SweepSummary> {
  const db = getFirestore();
  const todayKey = getDateKeyInTimezone(referenceDate, SCHOOL_TIMEZONE);
  const summary: SweepSummary = {
    todayKey,
    scannedCount: 0,
    sentCount: 0,
    skippedAlreadySentCount: 0,
    skippedPaidOrInactiveCount: 0,
    sentDetails: [],
  };

  const batchSize = 200;
  let lastDoc: FirebaseFirestore.QueryDocumentSnapshot | null = null;

  for (;;) {
    let q: FirebaseFirestore.Query = db
      .collection(COLLECTIONS.installments)
      .where('planStatus', '==', 'active')
      .where('status', 'in', ['pending', 'partial']);

    if (filterStudentUserId) {
      q = q.where('studentUserId', '==', filterStudentUserId);
    }

    q = q.orderBy('dueDate', 'asc').limit(batchSize);

    if (lastDoc) {
      q = q.startAfter(lastDoc);
    }

    const snap = await q.get();
    if (snap.empty) {
      break;
    }

    for (const instDoc of snap.docs) {
      summary.scannedCount += 1;
      const inst = instDoc.data();
      const dueDateKey = inst.dueDateKey as string | undefined;
      if (!dueDateKey) {
        summary.skippedPaidOrInactiveCount += 1;
        continue;
      }

      const amountCents = (inst.amountCents as number) ?? 0;
      const paidAmountCents = (inst.paidAmountCents as number) ?? 0;
      const remainingCents = amountCents - paidAmountCents;
      if (remainingCents <= 0) {
        summary.skippedPaidOrInactiveCount += 1;
        continue;
      }

      const initialDecision = evaluateReminderDecision({
        todayKey,
        dueDateKey,
        referenceDate,
        installmentLabel: (inst.label as string) ?? 'Échéance',
        feeLabel: (inst.feeLabel as string) ?? 'Frais de scolarité',
        remainingCents,
      });

      if (!initialDecision) {
        continue;
      }

      const dispatchKey = `${instDoc.id}_${initialDecision.milestone}_${dueDateKey}`;

      type TxOutcome =
        | { outcome: 'already_sent' }
        | { outcome: 'ineligible' }
        | {
            outcome: 'dispatched';
            userId: string;
            notificationId: string;
            title: string;
            body: string;
            notificationType: NotificationType;
            tuitionFeeId: string;
            planId: string;
            milestone: string;
          };

      try {
        const txOutcome: TxOutcome = await db.runTransaction(async (tx) => {
          const dispatchRef = db
            .collection(COLLECTIONS.installmentNotificationDispatches)
            .doc(dispatchKey);
          const instRef = instDoc.ref;
          const planId = inst.planId as string;
          const tuitionFeeId = inst.tuitionFeeId as string;
          const studentUserId = inst.studentUserId as string;
          const planRef = db
            .collection(COLLECTIONS.installmentPlans)
            .doc(planId);
          const feeRef = db
            .collection(COLLECTIONS.tuitionFees)
            .doc(tuitionFeeId);
          const userRef = db
            .collection(COLLECTIONS.users)
            .doc(studentUserId);

          const [dispatchSnap, freshInstSnap, planSnap, feeSnap, userSnap] =
            await Promise.all([
              tx.get(dispatchRef),
              tx.get(instRef),
              tx.get(planRef),
              tx.get(feeRef),
              tx.get(userRef),
            ]);

          if (dispatchSnap.exists) {
            return { outcome: 'already_sent' };
          }
          if (
            !freshInstSnap.exists ||
            !planSnap.exists ||
            !feeSnap.exists ||
            !userSnap.exists
          ) {
            return { outcome: 'ineligible' };
          }

          const freshInst = freshInstSnap.data()!;
          const freshPlan = planSnap.data()!;
          const freshFee = feeSnap.data()!;
          const freshUser = userSnap.data()!;

          const freshRemaining =
            ((freshInst.amountCents as number) ?? 0) -
            ((freshInst.paidAmountCents as number) ?? 0);

          // Arrêt immédiat : aucun rappel si échéance soldée, plan non actif,
          // frais archivé, compte étudiant désactivé ou date limite modifiée entre-temps.
          if (
            (freshInst.status !== 'pending' && freshInst.status !== 'partial') ||
            freshRemaining <= 0 ||
            freshInst.dueDateKey !== dueDateKey ||
            freshPlan.status !== 'active' ||
            freshFee.isArchived === true ||
            freshUser.isActive !== true
          ) {
            return { outcome: 'ineligible' };
          }

          const freshDecision = evaluateReminderDecision({
            todayKey,
            dueDateKey,
            referenceDate,
            installmentLabel: (freshInst.label as string) ?? 'Échéance',
            feeLabel: (freshFee.label as string) ?? 'Frais de scolarité',
            remainingCents: freshRemaining,
          });
          if (!freshDecision) {
            return { outcome: 'ineligible' };
          }

          const now = FieldValue.serverTimestamp();
          const notifRef = db
            .collection(COLLECTIONS.notifications)
            .doc(dispatchKey);

          tx.set(dispatchRef, {
            installmentId: instDoc.id,
            planId,
            tuitionFeeId,
            studentUserId,
            milestone: freshDecision.milestone,
            notificationType: freshDecision.notificationType,
            dueDateKey,
            sentDateKey: todayKey,
            notificationId: notifRef.id,
            createdAt: now,
          });

          tx.set(notifRef, {
            userId: studentUserId,
            title: freshDecision.title.slice(0, 150),
            body: freshDecision.body.slice(0, 500),
            type: freshDecision.notificationType,
            relatedPaymentId: null,
            relatedTuitionFeeId: tuitionFeeId,
            relatedInstallmentPlanId: planId,
            relatedInstallmentId: instDoc.id,
            isRead: false,
            readAt: null,
            createdAt: now,
          });

          return {
            outcome: 'dispatched',
            userId: studentUserId,
            notificationId: notifRef.id,
            title: freshDecision.title.slice(0, 150),
            body: freshDecision.body.slice(0, 500),
            notificationType: freshDecision.notificationType,
            tuitionFeeId,
            planId,
            milestone: freshDecision.milestone,
          };
        });

        if (txOutcome.outcome === 'already_sent') {
          summary.skippedAlreadySentCount += 1;
        } else if (txOutcome.outcome === 'ineligible') {
          summary.skippedPaidOrInactiveCount += 1;
        } else {
          summary.sentCount += 1;
          summary.sentDetails.push({
            installmentId: instDoc.id,
            milestone: txOutcome.milestone,
            notificationType: txOutcome.notificationType,
            dispatchKey,
          });

          // Envoi push FCM hors transaction (fonctionne même app fermée)
          await sendPushToUserTokens({
            userId: txOutcome.userId,
            notificationId: txOutcome.notificationId,
            title: txOutcome.title,
            body: txOutcome.body,
            type: txOutcome.notificationType,
            relatedPaymentId: null,
            relatedTuitionFeeId: txOutcome.tuitionFeeId,
            relatedInstallmentPlanId: txOutcome.planId,
            relatedInstallmentId: instDoc.id,
          });
        }
      } catch (err: unknown) {
        logger.error(
          'runInstallmentRemindersSweep: échec traitement échéance',
          { installmentId: instDoc.id, dispatchKey, err },
        );
      }
    }

    lastDoc = snap.docs[snap.docs.length - 1];
    if (snap.size < batchSize) {
      break;
    }
  }

  logger.info('runInstallmentRemindersSweep terminé', {
    todayKey: summary.todayKey,
    filterStudentUserId: filterStudentUserId ?? 'all',
    scannedCount: summary.scannedCount,
    sentCount: summary.sentCount,
    skippedAlreadySentCount: summary.skippedAlreadySentCount,
    skippedPaidOrInactiveCount: summary.skippedPaidOrInactiveCount,
  });

  return summary;
}

/**
 * Job planifié sécurisé (Cloud Scheduler + IAM/OIDC) exécuté automatiquement
 * toutes les heures (sans aucune interaction admin) :
 * - Envoie les 3 alertes avant la fin du mois / date limite (J-10..J-6, J-5..J-1, J0)
 * - Stoppe immédiatement si payé
 * - Envoie ensuite une alerte urgente toutes les 6 heures si toujours impayé.
 */
export const sendScheduledInstallmentReminders = onSchedule(
  {
    schedule: '0 * * * *',
    timeZone: SCHOOL_TIMEZONE,
    region: REGION,
    timeoutSeconds: 300,
    memory: '256MiB',
  },
  async () => {
    await runInstallmentRemindersSweep(new Date());
  },
);

/**
 * Synchronisation automatique côté étudiant (Web & Mobile) :
 * vérifie uniquement les propres échéances de l'étudiant connecté et déclenche
 * toute alerte due (1/3, 2/3, 3/3 ou relance 6h) de façon 100 % idempotente.
 */
export const syncMyPaymentAlerts = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError(
      'unauthenticated',
      'Authentification requise pour synchroniser les alertes de paiement.',
    );
  }
  return await runInstallmentRemindersSweep(new Date(), uid);
});

/**
 * Permet à un administrateur actif de déclencher un contrôle manuel des rappels
 * (et permet de simuler une date cible en émulateur local pour les tests automatisés).
 * Toujours 100 % idempotent : aucun doublon possible.
 */
export const triggerInstallmentRemindersCheck = onCall(async (request) => {
  await assertActiveAdmin(request);

  let referenceDate = new Date();
  if (
    process.env.FUNCTIONS_EMULATOR === 'true' &&
    request.data &&
    typeof request.data === 'object'
  ) {
    const payload = assertRecord(request.data);
    if (typeof payload.referenceDateIso === 'string') {
      const parsed = new Date(payload.referenceDateIso);
      if (Number.isNaN(parsed.getTime())) {
        throw new HttpsError(
          'invalid-argument',
          'referenceDateIso invalide.',
        );
      }
      referenceDate = parsed;
    }
  }

  return await runInstallmentRemindersSweep(referenceDate);
});

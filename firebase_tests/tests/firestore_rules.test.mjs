import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, it, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  Timestamp,
  serverTimestamp,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PROJECT_ROOT = path.resolve(__dirname, '..', '..');
const PROJECT_ID = 'scolapay-86da7';
const FIREBASE_CONFIG = JSON.parse(
  readFileSync(path.join(PROJECT_ROOT, 'firebase.json'), 'utf8'),
);
const FIRESTORE_HOST = FIREBASE_CONFIG.emulators?.firestore?.host ?? '127.0.0.1';
const FIRESTORE_PORT = FIREBASE_CONFIG.emulators?.firestore?.port ?? 8085;

const ADMIN_UID = 'admin-uid-1';
const DISABLED_ADMIN_UID = 'admin-uid-disabled';
const STUDENT1_UID = 'student-uid-1';
const STUDENT2_UID = 'student-uid-2';
const DISABLED_STUDENT_UID = 'student-uid-disabled';
const STUDENT1_ID = 'student-doc-1';
const STUDENT2_ID = 'student-doc-2';
const DISABLED_STUDENT_ID = 'student-doc-disabled';
const FEE1_ACTIVE_ID = 'fee-active-1';
const FEE1_ARCHIVED_ID = 'fee-archived-1';
const FEE2_ACTIVE_ID = 'fee-active-2';
const PAYMENT1_ID = 'payment-doc-1';
const PAYMENT2_ID = 'payment-doc-2';
const NOW = Timestamp.fromDate(new Date('2026-09-01T10:00:00.000Z'));
const DUE = Timestamp.fromDate(new Date('2026-10-15T23:59:59.000Z'));

let testEnv;

function makeUserDoc({
  email,
  fullName,
  role,
  studentId = null,
  isActive = true,
  fcmTokens = [],
}) {
  return {
    email,
    fullName,
    role,
    studentId,
    isActive,
    fcmTokens,
    authSyncStatus: 'synced',
    authSyncError: null,
    lastAccessChangeAt: null,
    lastAccessChangeBy: null,
    lastAccessChangeReason: null,
    createdAt: NOW,
    updatedAt: NOW,
  };
}

function makeStudentDoc({
  userId,
  studentNumber,
  firstName,
  lastName,
  email,
  installmentAuthorizationStatus = 'not_authorized',
}) {
  const isDecided = installmentAuthorizationStatus !== 'not_authorized';
  return {
    userId,
    studentNumber,
    firstName,
    lastName,
    email,
    phone: '+33600000001',
    program: 'Licence Informatique',
    academicYear: '2026-2027',
    isActive: true,
    installmentAuthorizationStatus,
    installmentAuthUpdatedAt: isDecided ? NOW : null,
    installmentAuthUpdatedBy: isDecided ? ADMIN_UID : null,
    installmentAuthReason: isDecided ? 'Décision administrative' : null,
    createdAt: NOW,
    updatedAt: NOW,
  };
}

function makeFeeDoc({
  studentId,
  studentUserId,
  label = 'Scolarité 2026-2027',
  totalAmountCents = 150000,
  paidAmountCents = 50000,
  isArchived = false,
  activeInstallmentPlanId = null,
}) {
  return {
    studentId,
    studentUserId,
    label,
    academicYear: '2026-2027',
    totalAmountCents,
    paidAmountCents,
    currency: 'EUR',
    dueDate: DUE,
    isArchived,
    archivedAt: isArchived ? NOW : null,
    archivedBy: isArchived ? ADMIN_UID : null,
    archiveReason: isArchived ? 'Frais clôturé' : null,
    reactivatedAt: null,
    reactivatedBy: null,
    reactivationReason: null,
    reactivationCount: 0,
    activeInstallmentPlanId,
    createdBy: ADMIN_UID,
    createdAt: NOW,
    updatedAt: NOW,
  };
}

function makePaymentDoc({
  paymentId,
  studentId,
  studentUserId,
  tuitionFeeId,
  amountCents = 50000,
}) {
  return {
    studentId,
    studentUserId,
    tuitionFeeId,
    amountCents,
    currency: 'EUR',
    paidAt: NOW,
    method: 'bank_transfer',
    reference: `VIR-${paymentId}`,
    status: 'validated',
    notes: null,
    receiptId: paymentId,
    receiptStatus: 'ready',
    recordedBy: ADMIN_UID,
    cancelledAt: null,
    cancelledBy: null,
    cancellationReason: null,
    createdAt: NOW,
    updatedAt: NOW,
  };
}

function makeReceiptDoc({
  receiptId,
  studentId,
  studentUserId,
  amountCents = 50000,
}) {
  return {
    receiptNumber: `REC-2026-${receiptId}`,
    paymentId: receiptId,
    paymentReference: `VIR-${receiptId}`,
    studentId,
    studentUserId,
    amountCents,
    currency: 'EUR',
    status: 'ready',
    pdfStoragePath: `receipts/${studentUserId}/${receiptId}.pdf`,
    pdfUrl: null,
    generationAttempts: 1,
    lastError: null,
    generatedAt: NOW,
    voidedAt: null,
    voidedBy: null,
    voidReason: null,
    issuedAt: NOW,
    issuedBy: ADMIN_UID,
    updatedAt: NOW,
  };
}

async function seedDatabase() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();

    await setDoc(
      doc(db, 'users', ADMIN_UID),
      makeUserDoc({
        email: 'admin@scolapay.fr',
        fullName: 'Alice Admin',
        role: 'admin',
      }),
    );
    await setDoc(
      doc(db, 'users', DISABLED_ADMIN_UID),
      makeUserDoc({
        email: 'old.admin@scolapay.fr',
        fullName: 'Ancien Admin',
        role: 'admin',
        isActive: false,
      }),
    );
    await setDoc(
      doc(db, 'users', STUDENT1_UID),
      makeUserDoc({
        email: 'etudiant1@scolapay.fr',
        fullName: 'Paul Martin',
        role: 'student',
        studentId: STUDENT1_ID,
      }),
    );
    await setDoc(
      doc(db, 'users', STUDENT2_UID),
      makeUserDoc({
        email: 'etudiant2@scolapay.fr',
        fullName: 'Claire Dupont',
        role: 'student',
        studentId: STUDENT2_ID,
      }),
    );
    await setDoc(
      doc(db, 'users', DISABLED_STUDENT_UID),
      makeUserDoc({
        email: 'suspendu@scolapay.fr',
        fullName: 'Compte Suspendu',
        role: 'student',
        studentId: DISABLED_STUDENT_ID,
        isActive: false,
      }),
    );

    await setDoc(
      doc(db, 'students', STUDENT1_ID),
      makeStudentDoc({
        userId: STUDENT1_UID,
        studentNumber: 'ETU-2026-0001',
        firstName: 'Paul',
        lastName: 'Martin',
        email: 'etudiant1@scolapay.fr',
      }),
    );
    await setDoc(
      doc(db, 'students', STUDENT2_ID),
      makeStudentDoc({
        userId: STUDENT2_UID,
        studentNumber: 'ETU-2026-0002',
        firstName: 'Claire',
        lastName: 'Dupont',
        email: 'etudiant2@scolapay.fr',
      }),
    );
    await setDoc(
      doc(db, 'students', DISABLED_STUDENT_ID),
      makeStudentDoc({
        userId: DISABLED_STUDENT_UID,
        studentNumber: 'ETU-2026-0003',
        firstName: 'Compte',
        lastName: 'Suspendu',
        email: 'suspendu@scolapay.fr',
      }),
    );

    await setDoc(
      doc(db, 'tuition_fees', FEE1_ACTIVE_ID),
      makeFeeDoc({
        studentId: STUDENT1_ID,
        studentUserId: STUDENT1_UID,
        totalAmountCents: 150000,
        paidAmountCents: 50000,
        isArchived: false,
      }),
    );
    await setDoc(
      doc(db, 'tuition_fees', FEE1_ARCHIVED_ID),
      makeFeeDoc({
        studentId: STUDENT1_ID,
        studentUserId: STUDENT1_UID,
        label: 'Ancien frais archivé',
        totalAmountCents: 80000,
        paidAmountCents: 0,
        isArchived: true,
      }),
    );
    await setDoc(
      doc(db, 'tuition_fees', FEE2_ACTIVE_ID),
      makeFeeDoc({
        studentId: STUDENT2_ID,
        studentUserId: STUDENT2_UID,
        totalAmountCents: 120000,
        paidAmountCents: 20000,
        isArchived: false,
      }),
    );

    await setDoc(
      doc(db, 'tuition_fees', FEE1_ARCHIVED_ID, 'lifecycle_logs', 'log-1'),
      {
        action: 'archived',
        performedBy: ADMIN_UID,
        performedAt: NOW,
        reason: 'Frais clôturé',
        previousIsArchived: false,
        newIsArchived: true,
      },
    );

    await setDoc(
      doc(db, 'payments', PAYMENT1_ID),
      makePaymentDoc({
        paymentId: PAYMENT1_ID,
        studentId: STUDENT1_ID,
        studentUserId: STUDENT1_UID,
        tuitionFeeId: FEE1_ACTIVE_ID,
      }),
    );
    await setDoc(
      doc(db, 'payments', PAYMENT2_ID),
      makePaymentDoc({
        paymentId: PAYMENT2_ID,
        studentId: STUDENT2_ID,
        studentUserId: STUDENT2_UID,
        tuitionFeeId: FEE2_ACTIVE_ID,
        amountCents: 20000,
      }),
    );

    await setDoc(
      doc(db, 'receipts', PAYMENT1_ID),
      makeReceiptDoc({
        receiptId: PAYMENT1_ID,
        studentId: STUDENT1_ID,
        studentUserId: STUDENT1_UID,
      }),
    );
    await setDoc(
      doc(db, 'receipts', PAYMENT2_ID),
      makeReceiptDoc({
        receiptId: PAYMENT2_ID,
        studentId: STUDENT2_ID,
        studentUserId: STUDENT2_UID,
        amountCents: 20000,
      }),
    );

    await setDoc(doc(db, 'system_security', 'admin_registry'), {
      activeAdminUids: [ADMIN_UID],
      activeAdminCount: 1,
      updatedAt: NOW,
    });

    await setDoc(doc(db, 'notifications', 'notif-1'), {
      userId: STUDENT1_UID,
      title: 'Paiement validé',
      body: 'Votre paiement de 500,00 € a été validé.',
      type: 'payment_recorded',
      relatedPaymentId: PAYMENT1_ID,
      relatedTuitionFeeId: FEE1_ACTIVE_ID,
      relatedInstallmentPlanId: null,
      relatedInstallmentId: null,
      isRead: false,
      readAt: null,
      createdAt: NOW,
    });
    await setDoc(doc(db, 'notifications', 'notif-2'), {
      userId: STUDENT2_UID,
      title: 'Rappel de frais',
      body: 'Rappel d’échéance.',
      type: 'payment_reminder',
      relatedPaymentId: null,
      relatedTuitionFeeId: FEE2_ACTIVE_ID,
      relatedInstallmentPlanId: null,
      relatedInstallmentId: null,
      isRead: false,
      readAt: null,
      createdAt: NOW,
    });

    // Données d'échéancier pour les tests de règles RBAC
    await setDoc(doc(db, 'tuition_fees', 'fee-with-plan-1'), makeFeeDoc({
      studentId: STUDENT1_ID,
      studentUserId: STUDENT1_UID,
      label: 'Scolarité sous échéancier',
      totalAmountCents: 180000,
      paidAmountCents: 0,
      activeInstallmentPlanId: 'plan-1',
    }));
    await setDoc(doc(db, 'installment_plans', 'plan-1'), {
      studentId: STUDENT1_ID,
      studentUserId: STUDENT1_UID,
      tuitionFeeId: 'fee-with-plan-1',
      feeLabel: 'Scolarité sous échéancier',
      academicYear: '2026-2027',
      currency: 'EUR',
      feeTotalAmountCents: 180000,
      initialFeePaidAmountCents: 0,
      plannedAmountCents: 180000,
      paidAmountCents: 0,
      installmentsCount: 3,
      status: 'active',
      version: 1,
      notes: null,
      createdBy: ADMIN_UID,
      updatedBy: ADMIN_UID,
      createdAt: NOW,
      updatedAt: NOW,
    });
    await setDoc(doc(db, 'installment_plans', 'plan-1', 'history', 'h-1'), {
      action: 'created',
      version: 1,
      performedBy: ADMIN_UID,
      performedAt: NOW,
      reason: 'Création initiale',
    });
    await setDoc(doc(db, 'installments', 'inst-1'), {
      planId: 'plan-1',
      studentId: STUDENT1_ID,
      studentUserId: STUDENT1_UID,
      tuitionFeeId: 'fee-with-plan-1',
      feeLabel: 'Scolarité sous échéancier',
      planStatus: 'active',
      sequenceNumber: 1,
      label: 'Échéance 1 / 3',
      amountCents: 60000,
      paidAmountCents: 0,
      currency: 'EUR',
      dueDate: DUE,
      dueDateKey: '2026-10-15',
      status: 'pending',
      paidAt: null,
      createdAt: NOW,
      updatedAt: NOW,
    });
    await setDoc(doc(db, 'installment_plans', 'plan-2'), {
      studentId: STUDENT2_ID,
      studentUserId: STUDENT2_UID,
      tuitionFeeId: FEE2_ACTIVE_ID,
      feeLabel: 'Autre échéancier',
      academicYear: '2026-2027',
      currency: 'EUR',
      feeTotalAmountCents: 120000,
      initialFeePaidAmountCents: 0,
      plannedAmountCents: 120000,
      paidAmountCents: 0,
      installmentsCount: 2,
      status: 'active',
      version: 1,
      notes: null,
      createdBy: ADMIN_UID,
      updatedBy: ADMIN_UID,
      createdAt: NOW,
      updatedAt: NOW,
    });
    await setDoc(doc(db, 'installment_notification_dispatches', 'inst-1_d_0_2026-10-15'), {
      installmentId: 'inst-1',
      createdAt: NOW,
    });
  });
}

describe('Firestore Security Rules — ScolaPay', () => {
  before(async () => {
    const rules = readFileSync(
      path.join(PROJECT_ROOT, 'firestore.rules'),
      'utf8',
    );
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        host: FIRESTORE_HOST,
        port: FIRESTORE_PORT,
        rules,
      },
    });
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
    await seedDatabase();
  });

  after(async () => {
    await testEnv.cleanup();
  });

  describe('Accès non authentifié', () => {
    it('refuse toute lecture et écriture sur toutes les collections', async () => {
      const db = testEnv.unauthenticatedContext().firestore();
      await assertFails(getDoc(doc(db, 'users', STUDENT1_UID)));
      await assertFails(getDoc(doc(db, 'students', STUDENT1_ID)));
      await assertFails(getDoc(doc(db, 'tuition_fees', FEE1_ACTIVE_ID)));
      await assertFails(getDoc(doc(db, 'payments', PAYMENT1_ID)));
      await assertFails(getDoc(doc(db, 'receipts', PAYMENT1_ID)));
      await assertFails(getDoc(doc(db, 'notifications', 'notif-1')));
      await assertFails(getDoc(doc(db, 'system_security', 'admin_registry')));
      await assertFails(getDoc(doc(db, 'unknown_collection', 'x')));
    });
  });

  describe('Collection users/{uid}', () => {
    it('autorise un étudiant actif ou désactivé à lire son propre profil, mais refuse les autres et list', async () => {
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      await assertSucceeds(getDoc(doc(student1Db, 'users', STUDENT1_UID)));
      await assertSucceeds(
        getDoc(doc(disabledDb, 'users', DISABLED_STUDENT_UID)),
      );
      await assertFails(getDoc(doc(student1Db, 'users', STUDENT2_UID)));
      await assertFails(getDocs(collection(student1Db, 'users')));
    });

    it('autorise un admin actif à lire et lister users, refuse un admin désactivé', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const disabledAdminDb = testEnv
        .authenticatedContext(DISABLED_ADMIN_UID)
        .firestore();

      await assertSucceeds(getDoc(doc(adminDb, 'users', STUDENT1_UID)));
      await assertSucceeds(getDocs(collection(adminDb, 'users')));
      await assertFails(getDoc(doc(disabledAdminDb, 'users', STUDENT1_UID)));
      await assertFails(getDocs(collection(disabledAdminDb, 'users')));
    });

    it('interdit create et delete sur users même pour un admin actif', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      await assertFails(
        setDoc(
          doc(adminDb, 'users', 'new-user-uid'),
          makeUserDoc({
            email: 'new@scolapay.fr',
            fullName: 'Nouveau',
            role: 'student',
            studentId: 'stu-new',
          }),
        ),
      );
      await assertFails(deleteDoc(doc(adminDb, 'users', STUDENT1_UID)));
    });

    it('autorise un propriétaire actif à mettre à jour fcmTokens + updatedAt uniquement', async () => {
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      await assertSucceeds(
        updateDoc(doc(student1Db, 'users', STUDENT1_UID), {
          fcmTokens: [
            'token-1',
            'token-2',
            'token-3',
            'token-4',
            'token-5',
            'token-6',
            'token-7',
            'token-8',
            'token-9',
            'token-10',
          ],
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus si > 10 tokens
      await assertFails(
        updateDoc(doc(student1Db, 'users', STUDENT1_UID), {
          fcmTokens: [
            't1',
            't2',
            't3',
            't4',
            't5',
            't6',
            't7',
            't8',
            't9',
            't10',
            't11',
          ],
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus si compte désactivé
      await assertFails(
        updateDoc(doc(disabledDb, 'users', DISABLED_STUDENT_UID), {
          fcmTokens: ['token-1'],
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus d'élévation de privilège (role / isActive / fullName)
      await assertFails(
        updateDoc(doc(student1Db, 'users', STUDENT1_UID), {
          role: 'admin',
          studentId: null,
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(student1Db, 'users', STUDENT1_UID), {
          fullName: 'Pirate',
          updatedAt: serverTimestamp(),
        }),
      );
      // Refus si fcmTokens invalide (> 20 items ou chaîne vide)
      await assertFails(
        updateDoc(doc(student1Db, 'users', STUDENT1_UID), {
          fcmTokens: ['   '],
          updatedAt: serverTimestamp(),
        }),
      );
    });

    it('autorise un admin actif à modifier uniquement fullName + updatedAt et interdit role/isActive/email/studentId', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();

      await assertSucceeds(
        updateDoc(doc(adminDb, 'users', STUDENT1_UID), {
          fullName: 'Paul-Henri Martin',
          updatedAt: serverTimestamp(),
        }),
      );

      await assertFails(
        updateDoc(doc(adminDb, 'users', STUDENT1_UID), {
          role: 'admin',
          studentId: null,
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'users', ADMIN_UID), {
          isActive: false,
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'users', STUDENT1_UID), {
          email: 'autre@scolapay.fr',
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'users', STUDENT1_UID), {
          authSyncStatus: 'failed',
          authSyncError: 'fake',
          updatedAt: serverTimestamp(),
        }),
      );
    });
  });

  describe('Collection students/{studentId}', () => {
    it('limite la lecture étudiant à sa propre fiche et bloque un étudiant désactivé', async () => {
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      await assertSucceeds(getDoc(doc(student1Db, 'students', STUDENT1_ID)));
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'students'),
            where('userId', '==', STUDENT1_UID),
          ),
        ),
      );
      await assertFails(getDoc(doc(student1Db, 'students', STUDENT2_ID)));
      await assertFails(getDocs(collection(student1Db, 'students')));
      await assertFails(
        getDoc(doc(disabledDb, 'students', DISABLED_STUDENT_ID)),
      );
    });

    it('interdit create et delete, autorise update admin sauf userId/email/createdAt', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();

      await assertFails(
        setDoc(
          doc(adminDb, 'students', 'new-student'),
          makeStudentDoc({
            userId: 'some-uid',
            studentNumber: 'ETU-99',
            firstName: 'A',
            lastName: 'B',
            email: 'ab@scolapay.fr',
          }),
        ),
      );
      await assertFails(deleteDoc(doc(adminDb, 'students', STUDENT1_ID)));

      await assertSucceeds(
        updateDoc(doc(adminDb, 'students', STUDENT1_ID), {
          program: 'Master Informatique',
          updatedAt: serverTimestamp(),
        }),
      );

      await assertFails(
        updateDoc(doc(adminDb, 'students', STUDENT1_ID), {
          email: 'change@scolapay.fr',
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'students', STUDENT1_ID), {
          userId: STUDENT2_UID,
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(student1Db, 'students', STUDENT1_ID), {
          phone: '+33699999999',
          updatedAt: serverTimestamp(),
        }),
      );
    });
  });

  describe('Collection tuition_fees/{feeId} et lifecycle_logs', () => {
    it('autorise la lecture selon le rôle et bloque les comptes désactivés', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      await assertSucceeds(getDocs(collection(adminDb, 'tuition_fees')));
      await assertSucceeds(
        getDoc(doc(student1Db, 'tuition_fees', FEE1_ACTIVE_ID)),
      );
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'tuition_fees'),
            where('studentUserId', '==', STUDENT1_UID),
          ),
        ),
      );
      await assertFails(
        getDoc(doc(student1Db, 'tuition_fees', FEE2_ACTIVE_ID)),
      );
      await assertFails(getDocs(collection(student1Db, 'tuition_fees')));
      await assertFails(
        getDocs(
          query(
            collection(disabledDb, 'tuition_fees'),
            where('studentUserId', '==', DISABLED_STUDENT_UID),
          ),
        ),
      );
    });

    it('autorise la création d’un frais valide par un admin actif avec paidAmountCents == 0', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();

      const validNewFee = {
        studentId: STUDENT1_ID,
        studentUserId: STUDENT1_UID,
        label: 'Frais d’inscription',
        academicYear: '2026-2027',
        totalAmountCents: 35000,
        paidAmountCents: 0,
        currency: 'EUR',
        dueDate: DUE,
        isArchived: false,
        archivedAt: null,
        archivedBy: null,
        archiveReason: null,
        reactivatedAt: null,
        reactivatedBy: null,
        reactivationReason: null,
        reactivationCount: 0,
        activeInstallmentPlanId: null,
        createdBy: ADMIN_UID,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      };

      await assertSucceeds(
        setDoc(doc(adminDb, 'tuition_fees', 'fee-new-valid'), validNewFee),
      );

      // Refus si paidAmountCents != 0
      await assertFails(
        setDoc(doc(adminDb, 'tuition_fees', 'fee-bad-paid'), {
          ...validNewFee,
          paidAmountCents: 1000,
        }),
      );

      // Refus si devise != EUR ou montant non entier
      await assertFails(
        setDoc(doc(adminDb, 'tuition_fees', 'fee-bad-currency'), {
          ...validNewFee,
          currency: 'USD',
        }),
      );
      await assertFails(
        setDoc(doc(adminDb, 'tuition_fees', 'fee-bad-float'), {
          ...validNewFee,
          totalAmountCents: 350.5,
        }),
      );

      // Refus si studentUserId ne correspond pas au document students/{studentId}
      await assertFails(
        setDoc(doc(adminDb, 'tuition_fees', 'fee-bad-student-link'), {
          ...validNewFee,
          studentUserId: STUDENT2_UID,
        }),
      );

      // Refus pour un étudiant
      await assertFails(
        setDoc(doc(student1Db, 'tuition_fees', 'fee-by-student'), {
          ...validNewFee,
          createdBy: STUDENT1_UID,
        }),
      );
    });

    it('bloque toute modification directe de paidAmountCents, archivage, réactivation, frais archivé et suppression', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();

      // Mise à jour métadonnées autorisée sur un frais actif (>= paidAmountCents)
      await assertSucceeds(
        updateDoc(doc(adminDb, 'tuition_fees', FEE1_ACTIVE_ID), {
          label: 'Scolarité 2026-2027 (ajustée)',
          totalAmountCents: 160000,
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus si totalAmountCents < paidAmountCents (50000)
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', FEE1_ACTIVE_ID), {
          totalAmountCents: 40000,
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus strict si l'admin tente de modifier paidAmountCents directement
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', FEE1_ACTIVE_ID), {
          paidAmountCents: 100000,
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus strict si l'admin tente d'archiver directement côté client
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', FEE1_ACTIVE_ID), {
          isArchived: true,
          archivedAt: serverTimestamp(),
          archivedBy: ADMIN_UID,
          archiveReason: 'Archivage direct client interdit',
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus strict si l'admin tente de réactiver directement côté client
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', FEE1_ARCHIVED_ID), {
          isArchived: false,
          reactivatedAt: serverTimestamp(),
          reactivatedBy: ADMIN_UID,
          reactivationReason: 'Réactivation directe client interdite',
          reactivationCount: 1,
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus strict d'éditer les métadonnées d'un frais déjà archivé
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', FEE1_ARCHIVED_ID), {
          label: 'Modif sur archivé',
          updatedAt: serverTimestamp(),
        }),
      );

      // Refus strict de toute suppression (même paidAmountCents == 0)
      await assertFails(
        deleteDoc(doc(adminDb, 'tuition_fees', FEE1_ARCHIVED_ID)),
      );
      await assertFails(
        deleteDoc(doc(adminDb, 'tuition_fees', FEE1_ACTIVE_ID)),
      );
    });

    it('restreint lifecycle_logs en lecture admin actif uniquement et interdit toute écriture client', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const logRef = doc(
        adminDb,
        'tuition_fees',
        FEE1_ARCHIVED_ID,
        'lifecycle_logs',
        'log-1',
      );

      await assertSucceeds(getDoc(logRef));
      await assertFails(
        getDoc(
          doc(
            student1Db,
            'tuition_fees',
            FEE1_ARCHIVED_ID,
            'lifecycle_logs',
            'log-1',
          ),
        ),
      );
      await assertFails(
        setDoc(
          doc(
            adminDb,
            'tuition_fees',
            FEE1_ARCHIVED_ID,
            'lifecycle_logs',
            'log-2',
          ),
          {
            action: 'reactivated',
            performedBy: ADMIN_UID,
            performedAt: serverTimestamp(),
            reason: 'Direct write interdite',
            previousIsArchived: true,
            newIsArchived: false,
          },
        ),
      );
      await assertFails(deleteDoc(logRef));
    });
  });

  describe('Collections 100 % serveur en écriture : payments, receipts, notifications, system_security', () => {
    it('autorise la lecture de payments/receipts selon RBAC mais interdit toute écriture client même admin', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      // Lectures autorisées
      await assertSucceeds(getDocs(collection(adminDb, 'payments')));
      await assertSucceeds(getDocs(collection(adminDb, 'receipts')));
      await assertSucceeds(getDoc(doc(student1Db, 'payments', PAYMENT1_ID)));
      await assertSucceeds(getDoc(doc(student1Db, 'receipts', PAYMENT1_ID)));
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'payments'),
            where('studentUserId', '==', STUDENT1_UID),
          ),
        ),
      );
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'receipts'),
            where('studentUserId', '==', STUDENT1_UID),
          ),
        ),
      );

      // Lectures interdites (autre étudiant, sans filtre, désactivé)
      await assertFails(getDoc(doc(student1Db, 'payments', PAYMENT2_ID)));
      await assertFails(getDoc(doc(student1Db, 'receipts', PAYMENT2_ID)));
      await assertFails(getDocs(collection(student1Db, 'payments')));
      await assertFails(getDocs(collection(student1Db, 'receipts')));
      await assertFails(
        getDocs(
          query(
            collection(disabledDb, 'payments'),
            where('studentUserId', '==', DISABLED_STUDENT_UID),
          ),
        ),
      );

      // Écritures client strictement interdites sur payments (même admin)
      await assertFails(
        setDoc(
          doc(adminDb, 'payments', 'payment-direct'),
          makePaymentDoc({
            paymentId: 'payment-direct',
            studentId: STUDENT1_ID,
            studentUserId: STUDENT1_UID,
            tuitionFeeId: FEE1_ACTIVE_ID,
          }),
        ),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'payments', PAYMENT1_ID), {
          status: 'cancelled',
        }),
      );
      await assertFails(deleteDoc(doc(adminDb, 'payments', PAYMENT1_ID)));

      // Écritures client strictement interdites sur receipts (même admin)
      await assertFails(
        setDoc(
          doc(adminDb, 'receipts', 'receipt-direct'),
          makeReceiptDoc({
            receiptId: 'receipt-direct',
            studentId: STUDENT1_ID,
            studentUserId: STUDENT1_UID,
          }),
        ),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'receipts', PAYMENT1_ID), { status: 'voided' }),
      );
      await assertFails(deleteDoc(doc(adminDb, 'receipts', PAYMENT1_ID)));
    });

    it('ferme complètement system_security et sécurise notifications (lecture RBAC + marquage lu uniquement par le destinataire actif)', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      // system_security reste totalement fermé même pour un admin actif
      await assertFails(
        getDoc(doc(adminDb, 'system_security', 'admin_registry')),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'system_security', 'admin_registry'), {
          activeAdminCount: 0,
        }),
      );

      // notifications : lecture selon RBAC
      await assertSucceeds(getDoc(doc(adminDb, 'notifications', 'notif-1')));
      await assertSucceeds(getDoc(doc(student1Db, 'notifications', 'notif-1')));
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'notifications'),
            where('userId', '==', STUDENT1_UID),
          ),
        ),
      );
      await assertFails(getDoc(doc(student1Db, 'notifications', 'notif-2')));
      await assertFails(getDocs(collection(student1Db, 'notifications')));
      await assertFails(getDoc(doc(disabledDb, 'notifications', 'notif-1')));

      // Création et suppression strictement interdites côté client (même admin)
      await assertFails(
        setDoc(doc(adminDb, 'notifications', 'notif-client-create'), {
          userId: STUDENT1_UID,
          title: 'Fake',
          body: 'Fake',
          type: 'payment_reminder',
          relatedPaymentId: null,
          relatedTuitionFeeId: null,
          isRead: false,
          readAt: null,
          createdAt: serverTimestamp(),
        }),
      );
      await assertFails(deleteDoc(doc(adminDb, 'notifications', 'notif-1')));

      // Refus si tentative de modifier le contenu ou si autre utilisateur
      await assertFails(
        updateDoc(doc(student1Db, 'notifications', 'notif-1'), {
          title: 'Piraté',
          isRead: true,
          readAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'notifications', 'notif-1'), {
          isRead: true,
          readAt: serverTimestamp(),
        }),
      );

      // Marquage comme lu autorisé par le destinataire actif (isRead: false -> true)
      await assertSucceeds(
        updateDoc(doc(student1Db, 'notifications', 'notif-1'), {
          isRead: true,
          readAt: serverTimestamp(),
        }),
      );

      // Impossible de repasser en non lu (true -> false)
      await assertFails(
        updateDoc(doc(student1Db, 'notifications', 'notif-1'), {
          isRead: false,
          readAt: null,
        }),
      );
    });

    it('protège installment_plans, installments, dispatches, autorisation étudiant et verrouille totalAmountCents/dueDate sur frais sous échéancier', async () => {
      const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
      const student1Db = testEnv.authenticatedContext(STUDENT1_UID).firestore();
      const disabledDb = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .firestore();

      // Lecture autorisée selon RBAC
      await assertSucceeds(getDocs(collection(adminDb, 'installment_plans')));
      await assertSucceeds(getDocs(collection(adminDb, 'installments')));
      await assertSucceeds(
        getDoc(doc(adminDb, 'installment_plans', 'plan-1', 'history', 'h-1')),
      );
      await assertSucceeds(
        getDoc(doc(student1Db, 'installment_plans', 'plan-1')),
      );
      await assertSucceeds(getDoc(doc(student1Db, 'installments', 'inst-1')));
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'installment_plans'),
            where('studentUserId', '==', STUDENT1_UID),
          ),
        ),
      );
      await assertSucceeds(
        getDocs(
          query(
            collection(student1Db, 'installments'),
            where('studentUserId', '==', STUDENT1_UID),
          ),
        ),
      );

      // Isolation stricte entre étudiants & historique réservé à l'admin
      await assertFails(getDoc(doc(student1Db, 'installment_plans', 'plan-2')));
      await assertFails(getDocs(collection(student1Db, 'installment_plans')));
      await assertFails(getDocs(collection(student1Db, 'installments')));
      await assertFails(
        getDoc(
          doc(student1Db, 'installment_plans', 'plan-1', 'history', 'h-1'),
        ),
      );
      await assertFails(getDoc(doc(disabledDb, 'installment_plans', 'plan-1')));

      // Dispatches planifiés : 100 % fermés aux clients (même admin)
      await assertFails(
        getDoc(
          doc(
            adminDb,
            'installment_notification_dispatches',
            'inst-1_d_0_2026-10-15',
          ),
        ),
      );

      // Écritures client interdites sur installment_plans et installments (même admin)
      await assertFails(
        updateDoc(doc(adminDb, 'installment_plans', 'plan-1'), {
          status: 'closed',
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'installments', 'inst-1'), {
          status: 'paid',
          paidAmountCents: 60000,
        }),
      );
      await assertFails(
        deleteDoc(doc(adminDb, 'installment_plans', 'plan-1')),
      );
      await assertFails(deleteDoc(doc(adminDb, 'installments', 'inst-1')));

      // Autorisation d'échelonnement immuable côté client (même admin)
      await assertFails(
        updateDoc(doc(adminDb, 'students', STUDENT1_ID), {
          installmentAuthorizationStatus: 'authorized',
          installmentAuthUpdatedAt: serverTimestamp(),
          installmentAuthUpdatedBy: ADMIN_UID,
          installmentAuthReason: 'Contournement interdit',
          updatedAt: serverTimestamp(),
        }),
      );

      // Frais sous échéancier : modification directe de totalAmountCents ou dueDate INTERDITE,
      // mais modification du libellé autorisée !
      await assertSucceeds(
        updateDoc(doc(adminDb, 'tuition_fees', 'fee-with-plan-1'), {
          label: 'Scolarité sous échéancier (libellé mis à jour)',
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', 'fee-with-plan-1'), {
          totalAmountCents: 200000,
          updatedAt: serverTimestamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(adminDb, 'tuition_fees', 'fee-with-plan-1'), {
          activeInstallmentPlanId: null,
          updatedAt: serverTimestamp(),
        }),
      );
    });
  });
});

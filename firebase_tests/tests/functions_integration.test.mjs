import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, it, before, after, beforeEach } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { initializeApp, deleteApp } from 'firebase/app';
import {
  getAuth,
  connectAuthEmulator,
  signInWithEmailAndPassword,
  signOut,
} from 'firebase/auth';
import {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  collection,
  Timestamp,
} from 'firebase/firestore';
import { getFunctions, connectFunctionsEmulator, httpsCallable } from 'firebase/functions';
import { ref, getBytes } from 'firebase/storage';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PROJECT_ROOT = path.resolve(__dirname, '..', '..');
const PROJECT_ID = 'scolapay-86da7';
const FIREBASE_CONFIG = JSON.parse(
  readFileSync(path.join(PROJECT_ROOT, 'firebase.json'), 'utf8'),
);

const AUTH_HOST = FIREBASE_CONFIG.emulators?.auth?.host ?? '127.0.0.1';
const AUTH_PORT = FIREBASE_CONFIG.emulators?.auth?.port ?? 9099;
const FIRESTORE_HOST = FIREBASE_CONFIG.emulators?.firestore?.host ?? '127.0.0.1';
const FIRESTORE_PORT = FIREBASE_CONFIG.emulators?.firestore?.port ?? 8085;
const STORAGE_HOST = FIREBASE_CONFIG.emulators?.storage?.host ?? '127.0.0.1';
const STORAGE_PORT = FIREBASE_CONFIG.emulators?.storage?.port ?? 9199;
const FUNCTIONS_HOST = FIREBASE_CONFIG.emulators?.functions?.host ?? '127.0.0.1';
const FUNCTIONS_PORT = FIREBASE_CONFIG.emulators?.functions?.port ?? 5001;

const REGION = 'europe-west1';
const NOW = Timestamp.fromDate(new Date('2026-09-01T10:00:00.000Z'));
const DUE = Timestamp.fromDate(new Date('2026-10-15T23:59:59.000Z'));

let testEnv;

async function clearAuthEmulator() {
  const res = await fetch(
    `http://${AUTH_HOST}:${AUTH_PORT}/emulator/v1/projects/${PROJECT_ID}/accounts`,
    { method: 'DELETE' },
  );
  assert.equal(res.ok, true, `clearAuthEmulator failed: ${res.status}`);
}

async function createAuthEmulatorUser(email, password) {
  const res = await fetch(
    `http://${AUTH_HOST}:${AUTH_PORT}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  assert.equal(res.ok, true, `createAuthEmulatorUser failed: ${res.status}`);
  const data = await res.json();
  return data.localId;
}

async function getAuthEmulatorUser(uid) {
  const res = await fetch(
    `http://${AUTH_HOST}:${AUTH_PORT}/identitytoolkit.googleapis.com/v1/projects/${PROJECT_ID}/accounts:lookup`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: 'Bearer owner',
      },
      body: JSON.stringify({ localId: [uid] }),
    },
  );
  assert.equal(res.ok, true);
  const data = await res.json();
  return data.users?.[0] ?? null;
}

function createClient(name) {
  const app = initializeApp(
    {
      apiKey: 'fake-api-key',
      projectId: PROJECT_ID,
      storageBucket: `${PROJECT_ID}.firebasestorage.app`,
    },
    name,
  );
  const auth = getAuth(app);
  connectAuthEmulator(auth, `http://${AUTH_HOST}:${AUTH_PORT}`, {
    disableWarnings: true,
  });
  const functions = getFunctions(app, REGION);
  connectFunctionsEmulator(functions, FUNCTIONS_HOST, FUNCTIONS_PORT);
  return { app, auth, functions };
}

async function seedBootstrapAdmin(email, password, fullName) {
  const uid = await createAuthEmulatorUser(email, password);
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', uid), {
      email,
      fullName,
      role: 'admin',
      studentId: null,
      isActive: true,
      fcmTokens: [],
      authSyncStatus: 'synced',
      authSyncError: null,
      lastAccessChangeAt: null,
      lastAccessChangeBy: null,
      lastAccessChangeReason: null,
      createdAt: NOW,
      updatedAt: NOW,
    });
    await setDoc(doc(db, 'system_security', 'admin_registry'), {
      activeAdminUids: [uid],
      activeAdminCount: 1,
      updatedAt: NOW,
    });
  });
  return uid;
}

describe('Cloud Functions 2nd Gen Integration — ScolaPay', () => {
  let admin1Uid;
  const clientA = createClient('client-a');
  const clientB = createClient('client-b');

  before(async () => {
    const firestoreRules = readFileSync(
      path.join(PROJECT_ROOT, 'firestore.rules'),
      'utf8',
    );
    const storageRules = readFileSync(
      path.join(PROJECT_ROOT, 'storage.rules'),
      'utf8',
    );
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        host: FIRESTORE_HOST,
        port: FIRESTORE_PORT,
        rules: firestoreRules,
      },
      storage: {
        host: STORAGE_HOST,
        port: STORAGE_PORT,
        rules: storageRules,
      },
    });
  });

  beforeEach(async () => {
    await signOut(clientA.auth);
    await signOut(clientB.auth);
    await clearAuthEmulator();
    await testEnv.clearFirestore();
    await testEnv.clearStorage();
    admin1Uid = await seedBootstrapAdmin(
      'admin1@scolapay.fr',
      'AdminPass123!',
      'Admin Principal',
    );
    await signInWithEmailAndPassword(
      clientA.auth,
      'admin1@scolapay.fr',
      'AdminPass123!',
    );
  });

  after(async () => {
    await deleteApp(clientA.app);
    await deleteApp(clientB.app);
    await testEnv.cleanup();
  });

  it('createUserAccount crée étudiant + admin, synchronise Auth et admin_registry', async () => {
    const createUser = httpsCallable(clientA.functions, 'createUserAccount');

    const studentRes = await createUser({
      role: 'student',
      email: 'paul.martin@scolapay.fr',
      password: 'Password123!',
      studentNumber: 'ETU-2026-0100',
      firstName: 'Paul',
      lastName: 'Martin',
      academicYear: '2026-2027',
      program: 'Licence 2',
      phone: '+33611223344',
    });

    const studentPayload = studentRes.data;
    assert.ok(studentPayload.uid);
    assert.ok(studentPayload.studentId);
    assert.equal(studentPayload.authSyncStatus, 'synced');

    const authUser = await getAuthEmulatorUser(studentPayload.uid);
    assert.equal(authUser.disabled, false);

    // Numéro étudiant dupliqué rejeté
    await assert.rejects(
      () =>
        createUser({
          role: 'student',
          email: 'autre@scolapay.fr',
          password: 'Password123!',
          studentNumber: 'ETU-2026-0100',
          firstName: 'Autre',
          lastName: 'Etudiant',
          academicYear: '2026-2027',
        }),
      { code: 'functions/already-exists' },
    );

    // Création d'un 2e admin met à jour admin_registry
    const admin2Res = await createUser({
      role: 'admin',
      email: 'admin2@scolapay.fr',
      password: 'AdminPass456!',
      fullName: 'Second Admin',
    });
    assert.equal(admin2Res.data.role, 'admin');

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const reg = await getDoc(
        doc(ctx.firestore(), 'system_security', 'admin_registry'),
      );
      assert.equal(reg.data().activeAdminCount, 2);
      assert.equal(reg.data().activeAdminUids.includes(admin2Res.data.uid), true);
    });
  });

  it('manageUserAccess refuse l’auto-désactivation et protège le dernier admin face à 2 désactivations concurrentes', async () => {
    const createUser = httpsCallable(clientA.functions, 'createUserAccount');
    const manageA = httpsCallable(clientA.functions, 'manageUserAccess');
    const manageB = httpsCallable(clientB.functions, 'manageUserAccess');

    // Auto-désactivation strictement refusée
    await assert.rejects(
      () =>
        manageA({
          targetUid: admin1Uid,
          isActive: false,
          reason: 'Auto-test interdit',
        }),
      { code: 'functions/failed-precondition' },
    );

    // Crée admin2 pour avoir exactement 2 admins actifs
    const admin2Res = await createUser({
      role: 'admin',
      email: 'admin2@scolapay.fr',
      password: 'AdminPass456!',
      fullName: 'Admin Deux',
    });
    const admin2Uid = admin2Res.data.uid;

    await signInWithEmailAndPassword(
      clientB.auth,
      'admin2@scolapay.fr',
      'AdminPass456!',
    );

    // 2 appels CONCURRENTS : admin1 désactive admin2 ET admin2 désactive admin1 simultanément
    const results = await Promise.allSettled([
      manageA({
        targetUid: admin2Uid,
        isActive: false,
        reason: 'Désactivation concurrente A',
      }),
      manageB({
        targetUid: admin1Uid,
        isActive: false,
        reason: 'Désactivation concurrente B',
      }),
    ]);

    const fulfilled = results.filter((r) => r.status === 'fulfilled');
    const rejected = results.filter((r) => r.status === 'rejected');

    // Exactement 1 réussit et 1 échoue (garantie dernier admin actif !)
    assert.equal(fulfilled.length, 1);
    assert.equal(rejected.length, 1);

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const reg = await getDoc(
        doc(ctx.firestore(), 'system_security', 'admin_registry'),
      );
      assert.equal(reg.data().activeAdminCount, 1);
      assert.equal(reg.data().activeAdminUids.length, 1);
    });
  });

  it('setTuitionFeeArchiveState trace archivage et réactivation dans lifecycle_logs et bloque paiement sur frais archivé', async () => {
    const createUser = httpsCallable(clientA.functions, 'createUserAccount');
    const setArchive = httpsCallable(
      clientA.functions,
      'setTuitionFeeArchiveState',
    );
    const recordPay = httpsCallable(clientA.functions, 'recordPayment');

    const { uid: studentUid, studentId } = (
      await createUser({
        role: 'student',
        email: 'claire@scolapay.fr',
        password: 'Password123!',
        studentNumber: 'ETU-2026-0200',
        firstName: 'Claire',
        lastName: 'Dupont',
        academicYear: '2026-2027',
      })
    ).data;

    const feeId = 'fee-lifecycle-1';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'tuition_fees', feeId), {
        studentId,
        studentUserId: studentUid,
        label: 'Scolarité Annuelle',
        academicYear: '2026-2027',
        totalAmountCents: 100000,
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
        createdBy: admin1Uid,
        createdAt: NOW,
        updatedAt: NOW,
      });
    });

    // Archivage
    const archRes = await setArchive({
      feeId,
      archive: true,
      reason: 'Annulation temporaire inscription',
    });
    assert.equal(archRes.data.isArchived, true);

    // Paiement sur frais archivé refusé
    await assert.rejects(
      () =>
        recordPay({
          clientRequestId: 'pay-on-archived',
          tuitionFeeId: feeId,
          amountCents: 20000,
          paidAtMillis: Date.now(),
          method: 'card',
          reference: 'CB-001',
        }),
      { code: 'functions/failed-precondition' },
    );

    // Réactivation traçable
    const reactRes = await setArchive({
      feeId,
      archive: false,
      reason: 'Inscription confirmée',
    });
    assert.equal(reactRes.data.isArchived, false);
    assert.equal(reactRes.data.reactivationCount, 1);

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const fee = (await getDoc(doc(db, 'tuition_fees', feeId))).data();
      assert.equal(fee.archiveReason, 'Annulation temporaire inscription');
      assert.equal(fee.reactivationReason, 'Inscription confirmée');
      assert.equal(fee.reactivationCount, 1);

      const logs = await getDocs(
        collection(db, 'tuition_fees', feeId, 'lifecycle_logs'),
      );
      assert.equal(logs.size, 2);
    });
  });

  it('recordPayment garantit l’idempotence stricte, génère un vrai PDF Storage, puis cancelPayment + retryReceiptGeneration', async () => {
    const createUser = httpsCallable(clientA.functions, 'createUserAccount');
    const recordPay = httpsCallable(clientA.functions, 'recordPayment');
    const cancelPay = httpsCallable(clientA.functions, 'cancelPayment');
    const retryReceipt = httpsCallable(
      clientA.functions,
      'retryReceiptGeneration',
    );
    const sendReminder = httpsCallable(
      clientA.functions,
      'sendPaymentReminder',
    );

    const { uid: studentUid, studentId } = (
      await createUser({
        role: 'student',
        email: 'lucas@scolapay.fr',
        password: 'Password123!',
        studentNumber: 'ETU-2026-0300',
        firstName: 'Lucas',
        lastName: 'Bernard',
        academicYear: '2026-2027',
      })
    ).data;

    const feeId = 'fee-pay-1';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'tuition_fees', feeId), {
        studentId,
        studentUserId: studentUid,
        label: 'Scolarité 2026-2027',
        academicYear: '2026-2027',
        totalAmountCents: 150000,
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
        createdBy: admin1Uid,
        createdAt: NOW,
        updatedAt: NOW,
      });
    });

    const paidAtMillis = new Date('2026-09-10T12:00:00.000Z').getTime();
    const paymentPayload = {
      clientRequestId: 'req-pay-001',
      tuitionFeeId: feeId,
      amountCents: 50000,
      paidAtMillis,
      method: 'bank_transfer',
      reference: 'VIR-2026-9001',
      notes: '1er versement',
    };

    // 1. Enregistrement initial + PDF généré dans Storage
    const payRes = await recordPay(paymentPayload);
    assert.equal(payRes.data.paymentId, 'req-pay-001');
    assert.equal(payRes.data.receiptStatus, 'ready');
    assert.equal(payRes.data.idempotentReplay, false);

    // Vérifie le PDF réellement stocké et téléchargeable par l'étudiant via storage.rules !
    const studentStorage = testEnv
      .authenticatedContext(studentUid)
      .storage(`gs://${PROJECT_ID}.firebasestorage.app`);
    const pdfBuffer = await getBytes(
      ref(studentStorage, `receipts/${studentUid}/req-pay-001.pdf`),
    );
    const pdfBytes = new Uint8Array(pdfBuffer);
    assert.equal(pdfBytes[0], 0x25); // '%'
    assert.equal(pdfBytes[1], 0x50); // 'P'
    assert.equal(pdfBytes[2], 0x44); // 'D'
    assert.equal(pdfBytes[3], 0x46); // 'F'

    // 2. Rejeu idempotent STRICTEMENT identique -> pas de doublon
    const replayRes = await recordPay(paymentPayload);
    assert.equal(replayRes.data.idempotentReplay, true);
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const fee = (
        await getDoc(doc(ctx.firestore(), 'tuition_fees', feeId))
      ).data();
      assert.equal(fee.paidAmountCents, 50000);
    });

    // 3. Même clientRequestId avec montant différent -> REFUS already-exists !
    await assert.rejects(
      () =>
        recordPay({
          ...paymentPayload,
          amountCents: 60000,
        }),
      { code: 'functions/already-exists' },
    );

    // 4. Simulation d'échec PDF + reprise idempotente via retryReceiptGeneration
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await updateDoc(doc(db, 'receipts', 'req-pay-001'), {
        status: 'failed',
        lastError: 'Simulated Storage timeout',
      });
      await updateDoc(doc(db, 'payments', 'req-pay-001'), {
        receiptStatus: 'failed',
      });
    });

    const retryRes = await retryReceipt({ paymentId: 'req-pay-001' });
    assert.equal(retryRes.data.receiptStatus, 'ready');

    // 5. Annulation -> status cancelled, receipt voided, paidAmountCents == 0
    const cancelRes = await cancelPay({
      paymentId: 'req-pay-001',
      reason: 'Erreur de montant saisi',
    });
    assert.equal(cancelRes.data.status, 'cancelled');
    assert.equal(cancelRes.data.receiptStatus, 'voided');

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const fee = (await getDoc(doc(db, 'tuition_fees', feeId))).data();
      const receipt = (await getDoc(doc(db, 'receipts', 'req-pay-001'))).data();
      assert.equal(fee.paidAmountCents, 0);
      assert.equal(receipt.status, 'voided');
    });

    // 6. Reprise PDF impossible sur un paiement annulé
    await assert.rejects(
      () => retryReceipt({ paymentId: 'req-pay-001' }),
      { code: 'functions/failed-precondition' },
    );

    // 7. Rejeu clientRequestId d'un paiement annulé refusé
    await assert.rejects(
      () => recordPay(paymentPayload),
      { code: 'functions/failed-precondition' },
    );

    // 8. Envoi d'un rappel de paiement + vérification des notifications automatiques
    const reminderRes = await sendReminder({ tuitionFeeId: feeId });
    assert.ok(reminderRes.data.notificationId);
    assert.equal(reminderRes.data.remainingAmountCents, 150000);

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const notifsSnap = await getDocs(collection(ctx.firestore(), 'notifications'));
      const types = notifsSnap.docs.map((d) => d.data().type);
      assert.equal(types.includes('payment_recorded'), true);
      assert.equal(types.includes('receipt_ready'), true);
      assert.equal(types.includes('payment_cancelled'), true);
      assert.equal(types.includes('payment_reminder'), true);
    });
  });

  it('gère le cycle complet des échéanciers, paiements partiels/annulations, modifications historisées et rappels automatiques anti-doublon (J-5, J0, retard)', async () => {
    const createUser = httpsCallable(clientA.functions, 'createUserAccount');
    const setAuth = httpsCallable(
      clientA.functions,
      'setStudentInstallmentAuthorization',
    );
    const createPlan = httpsCallable(
      clientA.functions,
      'createInstallmentPlan',
    );
    const updatePlan = httpsCallable(
      clientA.functions,
      'updateInstallmentPlan',
    );
    const setPlanStatus = httpsCallable(
      clientA.functions,
      'setInstallmentPlanStatus',
    );
    const recordPay = httpsCallable(clientA.functions, 'recordPayment');
    const cancelPay = httpsCallable(clientA.functions, 'cancelPayment');
    const setArchive = httpsCallable(
      clientA.functions,
      'setTuitionFeeArchiveState',
    );
    const runReminders = httpsCallable(
      clientA.functions,
      'triggerInstallmentRemindersCheck',
    );

    // 1. Crée un étudiant et un frais de 1 500,00 €
    const { uid: studentUid, studentId } = (
      await createUser({
        role: 'student',
        email: 'sophie@scolapay.fr',
        password: 'Password123!',
        studentNumber: 'ETU-2026-0400',
        firstName: 'Sophie',
        lastName: 'Laurent',
        academicYear: '2026-2027',
      })
    ).data;

    const feeId = 'fee-inst-1';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'tuition_fees', feeId), {
        studentId,
        studentUserId: studentUid,
        label: 'Scolarité Annuelle Échelonnée',
        academicYear: '2026-2027',
        totalAmountCents: 150000,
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
        createdBy: admin1Uid,
        createdAt: NOW,
        updatedAt: NOW,
      });
    });

    // 2. Étudiant ne peut jamais s'auto-autoriser ni créer un échéancier
    await signInWithEmailAndPassword(
      clientB.auth,
      'sophie@scolapay.fr',
      'Password123!',
    );
    const studentTryAuth = httpsCallable(
      clientB.functions,
      'setStudentInstallmentAuthorization',
    );
    await assert.rejects(
      () =>
        studentTryAuth({
          studentId,
          status: 'authorized',
          reason: 'Auto-tentative étudiante',
        }),
      { code: 'functions/permission-denied' },
    );

    // 3. Création refusée tant que l'étudiant n'est pas autorisé par l'admin
    await assert.rejects(
      () =>
        createPlan({
          tuitionFeeId: feeId,
          installments: [
            { amountCents: 50000, dueDateKey: '2026-10-15' },
            { amountCents: 50000, dueDateKey: '2026-11-15' },
            { amountCents: 50000, dueDateKey: '2026-12-15' },
          ],
        }),
      { code: 'functions/failed-precondition' },
    );

    // 4. L'admin autorise l'étudiant (historisé dans authorization_logs)
    await setAuth({
      studentId,
      status: 'authorized',
      reason: 'Validation direction financière',
    });

    // 5. Création refusée si somme != 150000
    await assert.rejects(
      () =>
        createPlan({
          tuitionFeeId: feeId,
          installments: [
            { amountCents: 50000, dueDateKey: '2026-10-15' },
            { amountCents: 50000, dueDateKey: '2026-11-15' },
          ],
        }),
      { code: 'functions/invalid-argument' },
    );

    // 6. Création valide d'un échéancier en 3 × 500,00 €
    const planRes = await createPlan({
      tuitionFeeId: feeId,
      installments: [
        { label: 'Échéance 1 / 3', amountCents: 50000, dueDateKey: '2026-10-15' },
        { label: 'Échéance 2 / 3', amountCents: 50000, dueDateKey: '2026-11-15' },
        { label: 'Échéance 3 / 3', amountCents: 50000, dueDateKey: '2026-12-15' },
      ],
    });
    const planId = planRes.data.planId;
    assert.ok(planId);
    assert.equal(planRes.data.version, 1);

    let insts = [];
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const snap = await getDocs(collection(ctx.firestore(), 'installments'));
      insts = snap.docs
        .map((d) => ({ id: d.id, ...d.data() }))
        .filter((d) => d.planId === planId)
        .sort((a, b) => a.sequenceNumber - b.sequenceNumber);
    });
    assert.equal(insts.length, 3);
    const [inst1, inst2, inst3] = insts;

    // 7. Paiement libre sans installmentId REFUSÉ tant que le plan est actif
    await assert.rejects(
      () =>
        recordPay({
          clientRequestId: 'pay-no-inst',
          tuitionFeeId: feeId,
          amountCents: 50000,
          paidAtMillis: Date.now(),
          method: 'card',
          reference: 'CB-NO-INST',
        }),
      { code: 'functions/failed-precondition' },
    );

    // 8. Surpaiement au-delà de l'échéance 1 REFUSÉ
    await assert.rejects(
      () =>
        recordPay({
          clientRequestId: 'pay-over-inst1',
          tuitionFeeId: feeId,
          installmentId: inst1.id,
          amountCents: 60000,
          paidAtMillis: Date.now(),
          method: 'card',
          reference: 'CB-OVER',
        }),
      { code: 'functions/failed-precondition' },
    );

    // 9. Paiement partiel (300 €) puis complément (200 €) sur l'échéance 1
    const partPay = await recordPay({
      clientRequestId: 'pay-inst1-part1',
      tuitionFeeId: feeId,
      installmentId: inst1.id,
      amountCents: 30000,
      paidAtMillis: new Date('2026-10-05T10:00:00.000Z').getTime(),
      method: 'bank_transfer',
      reference: 'VIR-INST1-A',
    });
    assert.equal(partPay.data.receiptStatus, 'ready');

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const d = (await getDoc(doc(ctx.firestore(), 'installments', inst1.id))).data();
      assert.equal(d.status, 'partial');
      assert.equal(d.paidAmountCents, 30000);
    });

    await recordPay({
      clientRequestId: 'pay-inst1-part2',
      tuitionFeeId: feeId,
      installmentId: inst1.id,
      amountCents: 20000,
      paidAtMillis: new Date('2026-10-08T10:00:00.000Z').getTime(),
      method: 'card',
      reference: 'CB-INST1-B',
    });

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const d = (await getDoc(doc(ctx.firestore(), 'installments', inst1.id))).data();
      assert.equal(d.status, 'paid');
      assert.equal(d.paidAmountCents, 50000);
    });

    // 10. Modification d'échéancier : verrouillage échéance 1 payée, ajustement 2 & 3 -> v2 historisé
    await assert.rejects(
      () =>
        updatePlan({
          planId,
          expectedVersion: 1,
          reason: 'Tentative modif échéance payée',
          installments: [
            { id: inst1.id, amountCents: 40000, dueDateKey: '2026-10-15' },
            { id: inst2.id, amountCents: 60000, dueDateKey: '2026-11-20' },
            { id: inst3.id, amountCents: 50000, dueDateKey: '2026-12-20' },
          ],
        }),
      { code: 'functions/failed-precondition' },
    );

    const updRes = await updatePlan({
      planId,
      expectedVersion: 1,
      reason: 'Report échéance 2 et ajustement échéance 3',
      installments: [
        { id: inst1.id, label: 'Échéance 1 / 3', amountCents: 50000, dueDateKey: '2026-10-15' },
        { id: inst2.id, label: 'Échéance 2 / 3', amountCents: 40000, dueDateKey: '2026-11-20' },
        { id: inst3.id, label: 'Échéance 3 / 3', amountCents: 60000, dueDateKey: '2026-12-20' },
      ],
    });
    assert.equal(updRes.data.version, 2);

    // 11. Rappels automatiques planifiés (J-5, J0, retard) + anti-doublon + exclusion échéance payée
    // a) J-5 de inst1 (2026-10-10) -> inst1 déjà payée => 0 notification !
    const rPaid = await runReminders({
      referenceDateIso: '2026-10-10T07:30:00.000Z',
    });
    assert.equal(rPaid.data.sentCount, 0);

    // b) J-5 de inst2 (dueDateKey = 2026-11-20 -> 2026-11-15) => 1 notification 'installment_upcoming'
    const rJ5 = await runReminders({
      referenceDateIso: '2026-11-15T07:30:00.000Z',
    });
    assert.equal(rJ5.data.sentCount, 1);
    assert.equal(rJ5.data.sentDetails[0].notificationType, 'installment_upcoming');

    // c) Rejeu le même jour => 0 doublon !
    const rJ5Replay = await runReminders({
      referenceDateIso: '2026-11-15T09:00:00.000Z',
    });
    assert.equal(rJ5Replay.data.sentCount, 0);
    assert.equal(rJ5Replay.data.skippedAlreadySentCount, 1);

    // d) Jour J de inst2 (2026-11-20) => 'installment_due_today'
    const rJ0 = await runReminders({
      referenceDateIso: '2026-11-20T07:30:00.000Z',
    });
    assert.equal(rJ0.data.sentCount, 1);
    assert.equal(rJ0.data.sentDetails[0].notificationType, 'installment_due_today');

    // e) Retard J+1 de inst2 (2026-11-21) => 'installment_overdue' (overdue_d1)
    const rLate1 = await runReminders({
      referenceDateIso: '2026-11-21T07:30:00.000Z',
    });
    assert.equal(rLate1.data.sentCount, 1);
    assert.equal(rLate1.data.sentDetails[0].notificationType, 'installment_overdue');

    // f) Rejeu à J+2 (2026-11-22) => 0 doublon (même tranche overdue_d1)
    const rLate2 = await runReminders({
      referenceDateIso: '2026-11-22T07:30:00.000Z',
    });
    assert.equal(rLate2.data.sentCount, 0);

    // 12. Suspension du plan : bloque les paiements ET met en pause les rappels (J+7 ignoré !)
    await setPlanStatus({
      planId,
      action: 'suspend',
      reason: 'Renégociation en cours',
    });

    await assert.rejects(
      () =>
        recordPay({
          clientRequestId: 'pay-while-suspended',
          tuitionFeeId: feeId,
          installmentId: inst2.id,
          amountCents: 40000,
          paidAtMillis: Date.now(),
          method: 'card',
          reference: 'CB-SUSP',
        }),
      { code: 'functions/failed-precondition' },
    );

    const rWhileSuspended = await runReminders({
      referenceDateIso: '2026-11-27T07:30:00.000Z', // J+7
    });
    assert.equal(rWhileSuspended.data.sentCount, 0);

    // 13. Réactivation + règlement complet -> plan passe automatiquement à 'completed'
    await setPlanStatus({
      planId,
      action: 'resume',
      reason: 'Accord confirmé',
    });
    await recordPay({
      clientRequestId: 'pay-inst2-full',
      tuitionFeeId: feeId,
      installmentId: inst2.id,
      amountCents: 40000,
      paidAtMillis: new Date('2026-11-28T10:00:00.000Z').getTime(),
      method: 'bank_transfer',
      reference: 'VIR-INST2',
    });
    await recordPay({
      clientRequestId: 'pay-inst3-full',
      tuitionFeeId: feeId,
      installmentId: inst3.id,
      amountCents: 60000,
      paidAtMillis: new Date('2026-12-10T10:00:00.000Z').getTime(),
      method: 'bank_transfer',
      reference: 'VIR-INST3',
    });

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const p = (await getDoc(doc(ctx.firestore(), 'installment_plans', planId))).data();
      assert.equal(p.status, 'completed');
      assert.equal(p.paidAmountCents, 150000);
    });

    // 14. Annulation d'un paiement sur plan soldé -> repasse le plan à 'active' !
    await cancelPay({
      paymentId: 'pay-inst3-full',
      reason: 'Virement rejeté par la banque',
    });

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const p = (await getDoc(doc(db, 'installment_plans', planId))).data();
      const i3 = (await getDoc(doc(db, 'installments', inst3.id))).data();
      const f = (await getDoc(doc(db, 'tuition_fees', feeId))).data();
      assert.equal(p.status, 'active');
      assert.equal(p.paidAmountCents, 90000);
      assert.equal(i3.status, 'pending');
      assert.equal(i3.paidAmountCents, 0);
      assert.equal(f.paidAmountCents, 90000);
    });

    // 15. Archivage du frais refusé tant que le plan n'est pas clôturé, puis clôture OK
    await assert.rejects(
      () => setArchive({ feeId, archive: true, reason: 'Archivage prématuré' }),
      { code: 'functions/failed-precondition' },
    );

    await setPlanStatus({
      planId,
      action: 'close',
      reason: 'Clôture définitive du plan',
    });

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const f = (await getDoc(doc(db, 'tuition_fees', feeId))).data();
      assert.equal(f.activeInstallmentPlanId, null);
      const historySnap = await getDocs(
        collection(db, 'installment_plans', planId, 'history'),
      );
      // created, updated, suspend, resume, close => 5 entrées d'audit
      assert.equal(historySnap.size, 5);
    });
  });
});

import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { initializeApp, deleteApp } from 'firebase/app';
import {
  getAuth,
  connectAuthEmulator,
  signInWithEmailAndPassword,
} from 'firebase/auth';
import {
  getFirestore,
  connectFirestoreEmulator,
  collection,
  doc,
  getDocs,
  query,
  setDoc,
  where,
  Timestamp,
  serverTimestamp,
} from 'firebase/firestore';
import {
  getFunctions,
  connectFunctionsEmulator,
  httpsCallable,
} from 'firebase/functions';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PROJECT_ROOT = path.resolve(__dirname, '..');
const PROJECT_ID = 'scolapay-86da7';
const CONFIG = JSON.parse(
  readFileSync(path.join(PROJECT_ROOT, 'firebase.json'), 'utf8'),
);

const AUTH_HOST = CONFIG.emulators?.auth?.host ?? '127.0.0.1';
const AUTH_PORT = CONFIG.emulators?.auth?.port ?? 9099;
const FIRESTORE_HOST = CONFIG.emulators?.firestore?.host ?? '127.0.0.1';
const FIRESTORE_PORT = CONFIG.emulators?.firestore?.port ?? 8085;
const FUNCTIONS_HOST = CONFIG.emulators?.functions?.host ?? '127.0.0.1';
const FUNCTIONS_PORT = CONFIG.emulators?.functions?.port ?? 5001;

async function createAuthUser(email, password) {
  const res = await fetch(
    `http://${AUTH_HOST}:${AUTH_PORT}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  if (!res.ok) {
    const txt = await res.text();
    throw new Error(`Auth signUp failed (${res.status}): ${txt}`);
  }
  const data = await res.json();
  return data.localId;
}

async function writeFirestoreAdminDoc(collectionPath, docId, fields) {
  const url = `http://${FIRESTORE_HOST}:${FIRESTORE_PORT}/v1/projects/${PROJECT_ID}/databases/(default)/documents/${collectionPath}/${docId}`;
  const res = await fetch(url, {
    method: 'PATCH',
    headers: {
      'Content-Type': 'application/json',
      Authorization: 'Bearer owner',
    },
    body: JSON.stringify({ fields }),
  });
  if (!res.ok) {
    const txt = await res.text();
    throw new Error(`Firestore REST write failed (${res.status}): ${txt}`);
  }
}

function toDateKey(date) {
  const y = date.getUTCFullYear().toString().padStart(4, '0');
  const m = (date.getUTCMonth() + 1).toString().padStart(2, '0');
  const d = date.getUTCDate().toString().padStart(2, '0');
  return `${y}-${m}-${d}`;
}

async function main() {
  // 1. Bootstrap du 1er administrateur local dans l'émulateur
  const adminEmail = 'admin@scolapay.fr';
  const adminPass = 'Admin123!';
  const adminUid = await createAuthUser(adminEmail, adminPass);
  const nowIso = new Date().toISOString();

  await writeFirestoreAdminDoc('users', adminUid, {
    email: { stringValue: adminEmail },
    fullName: { stringValue: 'Alice Directrice' },
    role: { stringValue: 'admin' },
    studentId: { nullValue: null },
    isActive: { booleanValue: true },
    fcmTokens: { arrayValue: { values: [] } },
    authSyncStatus: { stringValue: 'synced' },
    authSyncError: { nullValue: null },
    lastAccessChangeAt: { nullValue: null },
    lastAccessChangeBy: { nullValue: null },
    lastAccessChangeReason: { nullValue: null },
    createdAt: { timestampValue: nowIso },
    updatedAt: { timestampValue: nowIso },
  });

  await writeFirestoreAdminDoc('system_security', 'admin_registry', {
    activeAdminUids: {
      arrayValue: { values: [{ stringValue: adminUid }] },
    },
    activeAdminCount: { integerValue: '1' },
    updatedAt: { timestampValue: nowIso },
  });

  // 2. Connexion en tant qu'admin et utilisation des vraies Cloud Functions
  const app = initializeApp(
    {
      apiKey: 'fake-api-key',
      projectId: PROJECT_ID,
      storageBucket: `${PROJECT_ID}.firebasestorage.app`,
    },
    'seed-app',
  );
  const auth = getAuth(app);
  connectAuthEmulator(auth, `http://${AUTH_HOST}:${AUTH_PORT}`, {
    disableWarnings: true,
  });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, FIRESTORE_HOST, FIRESTORE_PORT);
  const functions = getFunctions(app, 'europe-west1');
  connectFunctionsEmulator(functions, FUNCTIONS_HOST, FUNCTIONS_PORT);

  await signInWithEmailAndPassword(auth, adminEmail, adminPass);

  const createUserAccount = httpsCallable(functions, 'createUserAccount');
  const setStudentInstallmentAuth = httpsCallable(
    functions,
    'setStudentInstallmentAuthorization',
  );
  const createInstallmentPlan = httpsCallable(
    functions,
    'createInstallmentPlan',
  );
  const recordPayment = httpsCallable(functions, 'recordPayment');

  // 3. Création d'un étudiant de démo via createUserAccount
  const studentRes = await createUserAccount({
    role: 'student',
    email: 'etudiant@scolapay.fr',
    password: 'Etudiant123!',
    studentNumber: 'ETU-2026-0001',
    firstName: 'Paul',
    lastName: 'Martin',
    academicYear: '2026-2027',
    program: 'Licence 2 Informatique',
    phone: '+33 6 12 34 56 78',
  });
  const { uid: studentUid, studentId } = studentRes.data;

  // 4. Création de 2 frais de scolarité pour l'étudiant (en centimes d'euros)
  const fee1Id = 'fee-scolarite-2026';
  const fee2Id = 'fee-inscription-2026';

  await setDoc(doc(db, 'tuition_fees', fee1Id), {
    studentId,
    studentUserId: studentUid,
    label: 'Frais de scolarité 2026-2027',
    academicYear: '2026-2027',
    totalAmountCents: 150000, // 1 500,00 €
    paidAmountCents: 0,
    currency: 'EUR',
    dueDate: Timestamp.fromDate(new Date('2026-12-31T23:59:59.000Z')),
    isArchived: false,
    archivedAt: null,
    archivedBy: null,
    archiveReason: null,
    reactivatedAt: null,
    reactivatedBy: null,
    reactivationReason: null,
    reactivationCount: 0,
    activeInstallmentPlanId: null,
    createdBy: adminUid,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });

  await setDoc(doc(db, 'tuition_fees', fee2Id), {
    studentId,
    studentUserId: studentUid,
    label: 'Frais d’inscription',
    academicYear: '2026-2027',
    totalAmountCents: 25000, // 250,00 €
    paidAmountCents: 0,
    currency: 'EUR',
    dueDate: Timestamp.fromDate(new Date('2026-10-15T23:59:59.000Z')),
    isArchived: false,
    archivedAt: null,
    archivedBy: null,
    archiveReason: null,
    reactivatedAt: null,
    reactivatedBy: null,
    reactivationReason: null,
    reactivationCount: 0,
    activeInstallmentPlanId: null,
    createdBy: adminUid,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });

  // 5. Autorisation et création d'un échéancier en 3 fois sur la scolarité (3 × 500,00 €)
  await setStudentInstallmentAuth({
    studentId,
    status: 'authorized',
    reason: 'Accord d’échelonnement validé par la direction financière',
  });

  const now = new Date();
  const due1 = new Date(now.getTime() - 20 * 86_400_000);
  const due2 = new Date(now.getTime() + 5 * 86_400_000); // J-5
  const due3 = new Date(now.getTime() + 35 * 86_400_000);

  const planRes = await createInstallmentPlan({
    tuitionFeeId: fee1Id,
    notes: 'Échéancier trimestriel 2026-2027',
    installments: [
      { label: 'Échéance 1 / 3', amountCents: 50000, dueDateKey: toDateKey(due1) },
      { label: 'Échéance 2 / 3', amountCents: 50000, dueDateKey: toDateKey(due2) },
      { label: 'Échéance 3 / 3', amountCents: 50000, dueDateKey: toDateKey(due3) },
    ],
  });
  const planId = planRes.data.planId;

  const instSnap = await getDocs(
    query(collection(db, 'installments'), where('planId', '==', planId)),
  );
  const firstInstallment = instSnap.docs.find(
    (d) => d.data().sequenceNumber === 1,
  );

  // 6. Enregistrement de 2 paiements réels + génération PDF dans Storage Emulator
  await recordPayment({
    clientRequestId: 'seed-pay-inscription-001',
    tuitionFeeId: fee2Id,
    amountCents: 25000, // 250,00 € (frais d'inscription soldé hors échéancier)
    paidAtMillis: new Date('2026-09-15T10:00:00.000Z').getTime(),
    method: 'card',
    reference: 'CB-2026-0001',
    notes: 'Règlement complet frais d’inscription',
  });

  await recordPayment({
    clientRequestId: 'seed-pay-scolarite-001',
    tuitionFeeId: fee1Id,
    installmentId: firstInstallment.id,
    amountCents: 50000, // 500,00 € (1re échéance soldée)
    paidAtMillis: new Date('2026-10-05T14:30:00.000Z').getTime(),
    method: 'bank_transfer',
    reference: 'VIR-2026-0042',
    notes: 'Règlement de la 1re échéance',
  });

  await deleteApp(app);
  console.log('SEED_OK');
  console.log('Admin   : admin@scolapay.fr / Admin123!');
  console.log('Etudiant: etudiant@scolapay.fr / Etudiant123!');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});

import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, it, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';
import {
  ref,
  getBytes,
  listAll,
  uploadBytes,
  deleteObject,
} from 'firebase/storage';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PROJECT_ROOT = path.resolve(__dirname, '..', '..');
const PROJECT_ID = 'scolapay-86da7';
const FIREBASE_CONFIG = JSON.parse(
  readFileSync(path.join(PROJECT_ROOT, 'firebase.json'), 'utf8'),
);
const FIRESTORE_HOST = FIREBASE_CONFIG.emulators?.firestore?.host ?? '127.0.0.1';
const FIRESTORE_PORT = FIREBASE_CONFIG.emulators?.firestore?.port ?? 8085;
const STORAGE_HOST = FIREBASE_CONFIG.emulators?.storage?.host ?? '127.0.0.1';
const STORAGE_PORT = FIREBASE_CONFIG.emulators?.storage?.port ?? 9199;

const ADMIN_UID = 'admin-uid-1';
const DISABLED_ADMIN_UID = 'admin-uid-disabled';
const STUDENT1_UID = 'student-uid-1';
const STUDENT2_UID = 'student-uid-2';
const DISABLED_STUDENT_UID = 'student-uid-disabled';
const GHOST_UID = 'user-without-doc';

const PDF_BYTES = new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x34]); // %PDF-1.4
const NOW = Timestamp.fromDate(new Date('2026-09-01T10:00:00.000Z'));

let testEnv;

function makeUserDoc({ email, fullName, role, studentId = null, isActive = true }) {
  return {
    email,
    fullName,
    role,
    studentId,
    isActive,
    fcmTokens: [],
    authSyncStatus: 'synced',
    authSyncError: null,
    lastAccessChangeAt: null,
    lastAccessChangeBy: null,
    lastAccessChangeReason: null,
    createdAt: NOW,
    updatedAt: NOW,
  };
}

async function seedUsersAndReceipts() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const storage = ctx.storage();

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
        fullName: 'Admin Désactivé',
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
        studentId: 'student-doc-1',
      }),
    );
    await setDoc(
      doc(db, 'users', STUDENT2_UID),
      makeUserDoc({
        email: 'etudiant2@scolapay.fr',
        fullName: 'Claire Dupont',
        role: 'student',
        studentId: 'student-doc-2',
      }),
    );
    await setDoc(
      doc(db, 'users', DISABLED_STUDENT_UID),
      makeUserDoc({
        email: 'suspendu@scolapay.fr',
        fullName: 'Compte Suspendu',
        role: 'student',
        studentId: 'student-doc-disabled',
        isActive: false,
      }),
    );

    await uploadBytes(
      ref(storage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
      PDF_BYTES,
      { contentType: 'application/pdf' },
    );
    await uploadBytes(
      ref(storage, `receipts/${STUDENT2_UID}/payment-doc-2.pdf`),
      PDF_BYTES,
      { contentType: 'application/pdf' },
    );
    await uploadBytes(
      ref(storage, `receipts/${DISABLED_STUDENT_UID}/payment-doc-disabled.pdf`),
      PDF_BYTES,
      { contentType: 'application/pdf' },
    );
    await uploadBytes(
      ref(storage, `receipts/${STUDENT1_UID}/not-a-pdf.txt`),
      PDF_BYTES,
      { contentType: 'text/plain' },
    );
  });
}

describe('Firebase Storage Security Rules — ScolaPay (get / list / write)', () => {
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
    await testEnv.clearFirestore();
    await testEnv.clearStorage();
    await seedUsersAndReceipts();
  });

  after(async () => {
    await testEnv.cleanup();
  });

  describe('Opération get (téléchargement PDF, budget <= 2 appels cross-service)', () => {
    it('autorise un administrateur actif à télécharger le reçu PDF de tout étudiant', async () => {
      const adminStorage = testEnv.authenticatedContext(ADMIN_UID).storage();
      await assertSucceeds(
        getBytes(
          ref(adminStorage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
        ),
      );
      await assertSucceeds(
        getBytes(
          ref(adminStorage, `receipts/${STUDENT2_UID}/payment-doc-2.pdf`),
        ),
      );
    });

    it('autorise un étudiant actif à télécharger uniquement son propre reçu PDF', async () => {
      const student1Storage = testEnv
        .authenticatedContext(STUDENT1_UID)
        .storage();

      await assertSucceeds(
        getBytes(
          ref(student1Storage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
        ),
      );
      await assertFails(
        getBytes(
          ref(student1Storage, `receipts/${STUDENT2_UID}/payment-doc-2.pdf`),
        ),
      );
    });

    it('refuse le téléchargement aux comptes désactivés, sans document users, ou non authentifiés', async () => {
      const disabledStudentStorage = testEnv
        .authenticatedContext(DISABLED_STUDENT_UID)
        .storage();
      const disabledAdminStorage = testEnv
        .authenticatedContext(DISABLED_ADMIN_UID)
        .storage();
      const ghostStorage = testEnv.authenticatedContext(GHOST_UID).storage();
      const anonStorage = testEnv.unauthenticatedContext().storage();

      await assertFails(
        getBytes(
          ref(
            disabledStudentStorage,
            `receipts/${DISABLED_STUDENT_UID}/payment-doc-disabled.pdf`,
          ),
        ),
      );
      await assertFails(
        getBytes(
          ref(
            disabledAdminStorage,
            `receipts/${STUDENT1_UID}/payment-doc-1.pdf`,
          ),
        ),
      );
      await assertFails(
        getBytes(
          ref(ghostStorage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
        ),
      );
      await assertFails(
        getBytes(
          ref(anonStorage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
        ),
      );
    });

    it('refuse le téléchargement de fichiers non PDF ou hors chemin autorisé', async () => {
      const adminStorage = testEnv.authenticatedContext(ADMIN_UID).storage();
      const student1Storage = testEnv
        .authenticatedContext(STUDENT1_UID)
        .storage();

      await assertFails(
        getBytes(ref(adminStorage, `receipts/${STUDENT1_UID}/not-a-pdf.txt`)),
      );
      await assertFails(
        getBytes(
          ref(student1Storage, `receipts/${STUDENT1_UID}/not-a-pdf.txt`),
        ),
      );
      await assertFails(getBytes(ref(adminStorage, 'other/secret.pdf')));
    });
  });

  describe('Opération list (explicitement interdite par allow list: if false)', () => {
    it('refuse listAll pour admin actif, étudiant propriétaire, autre étudiant et anonyme', async () => {
      const adminStorage = testEnv.authenticatedContext(ADMIN_UID).storage();
      const student1Storage = testEnv
        .authenticatedContext(STUDENT1_UID)
        .storage();
      const student2Storage = testEnv
        .authenticatedContext(STUDENT2_UID)
        .storage();
      const anonStorage = testEnv.unauthenticatedContext().storage();

      await assertFails(listAll(ref(adminStorage, `receipts/${STUDENT1_UID}`)));
      await assertFails(
        listAll(ref(student1Storage, `receipts/${STUDENT1_UID}`)),
      );
      await assertFails(
        listAll(ref(student2Storage, `receipts/${STUDENT1_UID}`)),
      );
      await assertFails(listAll(ref(anonStorage, `receipts/${STUDENT1_UID}`)));
    });
  });

  describe('Opération write (100 % serveur uniquement)', () => {
    it('refuse upload et suppression pour admin actif, étudiant et anonyme', async () => {
      const adminStorage = testEnv.authenticatedContext(ADMIN_UID).storage();
      const student1Storage = testEnv
        .authenticatedContext(STUDENT1_UID)
        .storage();
      const anonStorage = testEnv.unauthenticatedContext().storage();

      await assertFails(
        uploadBytes(
          ref(adminStorage, `receipts/${STUDENT1_UID}/new-receipt.pdf`),
          PDF_BYTES,
          { contentType: 'application/pdf' },
        ),
      );
      await assertFails(
        uploadBytes(
          ref(student1Storage, `receipts/${STUDENT1_UID}/fake-receipt.pdf`),
          PDF_BYTES,
          { contentType: 'application/pdf' },
        ),
      );
      await assertFails(
        uploadBytes(
          ref(anonStorage, `receipts/${STUDENT1_UID}/anon-receipt.pdf`),
          PDF_BYTES,
          { contentType: 'application/pdf' },
        ),
      );
      await assertFails(
        deleteObject(
          ref(adminStorage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
        ),
      );
      await assertFails(
        deleteObject(
          ref(student1Storage, `receipts/${STUDENT1_UID}/payment-doc-1.pdf`),
        ),
      );
    });
  });
});

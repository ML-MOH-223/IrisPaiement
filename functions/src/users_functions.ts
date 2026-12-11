import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { assertActiveAdmin } from './auth_guard';
import { ADMIN_REGISTRY_DOC_ID, COLLECTIONS, UserRole } from './config';
import {
  assertBoolean,
  assertNonEmptyString,
  assertRecord,
  assertUserRole,
  assertValidEmail,
  assertValidId,
  normalizeOptionalString,
} from './validators';

/**
 * Crée un compte utilisateur (admin ou student) de façon fiable avec compensation :
 * 1. Crée le compte Firebase Auth désactivé (disabled: true)
 * 2. Exécute la transaction Firestore (users + students si étudiant + admin_registry si admin)
 *    - En cas d'échec Firestore -> compensation par auth.deleteUser(uid)
 * 3. Active le compte Firebase Auth (disabled: false) et passe authSyncStatus à 'synced'
 *    - En cas d'échec d'activation Auth -> conserve Firestore et passe authSyncStatus à 'failed'
 */
export const createUserAccount = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const email = assertValidEmail(payload.email, 'email');
  const password = assertNonEmptyString(payload.password, 'password', 128);
  if (password.length < 8) {
    throw new HttpsError(
      'invalid-argument',
      'Le mot de passe initial doit contenir au moins 8 caractères.',
    );
  }
  const role: UserRole = assertUserRole(payload.role, 'role');

  let fullName: string;
  let studentNumber = '';
  let firstName = '';
  let lastName = '';
  let phone: string | null = null;
  let program: string | null = null;
  let academicYear = '';

  if (role === 'student') {
    firstName = assertNonEmptyString(payload.firstName, 'firstName', 80);
    lastName = assertNonEmptyString(payload.lastName, 'lastName', 80);
    fullName = `${firstName} ${lastName}`.trim();
    if (fullName.length > 120) {
      throw new HttpsError(
        'invalid-argument',
        'Le nom complet ne doit pas dépasser 120 caractères.',
      );
    }
    studentNumber = assertNonEmptyString(
      payload.studentNumber,
      'studentNumber',
      50,
    );
    phone = normalizeOptionalString(payload.phone, 'phone', 30);
    program = normalizeOptionalString(payload.program, 'program', 120);
    academicYear = assertNonEmptyString(
      payload.academicYear,
      'academicYear',
      20,
    );
  } else {
    fullName = assertNonEmptyString(payload.fullName, 'fullName', 120);
  }

  const db = getFirestore();
  const auth = getAuth();

  if (role === 'student') {
    const existingNumber = await db
      .collection(COLLECTIONS.students)
      .where('studentNumber', '==', studentNumber)
      .limit(1)
      .get();
    if (!existingNumber.empty) {
      throw new HttpsError(
        'already-exists',
        `Le numéro étudiant ${studentNumber} est déjà attribué.`,
      );
    }
  }

  // Étape 1 : création Firebase Auth désactivée par défaut
  let uid: string;
  try {
    const userRecord = await auth.createUser({
      email,
      password,
      displayName: fullName,
      disabled: true,
    });
    uid = userRecord.uid;
  } catch (err: unknown) {
    const code = (err as { code?: string })?.code;
    if (code === 'auth/email-already-exists') {
      throw new HttpsError(
        'already-exists',
        'Cette adresse e-mail est déjà utilisée par un autre compte.',
      );
    }
    logger.error('createUserAccount: échec création Firebase Auth', { err });
    throw new HttpsError(
      'internal',
      'Impossible de créer le compte d’authentification.',
    );
  }

  const studentRef =
    role === 'student' ? db.collection(COLLECTIONS.students).doc() : null;
  const studentId = studentRef ? studentRef.id : null;

  // Étape 2 : transaction Firestore atomique
  try {
    await db.runTransaction(async (tx) => {
      const userRef = db.collection(COLLECTIONS.users).doc(uid);
      const registryRef = db
        .collection(COLLECTIONS.systemSecurity)
        .doc(ADMIN_REGISTRY_DOC_ID);

      let nextAdminUids: string[] | null = null;
      if (role === 'admin') {
        const registrySnap = await tx.get(registryRef);
        const currentUids: string[] = registrySnap.exists
          ? ((registrySnap.data()?.activeAdminUids as string[] | undefined) ?? [])
          : [adminCtx.uid];
        nextAdminUids = Array.from(new Set([...currentUids, uid]));
      }

      const now = FieldValue.serverTimestamp();
      tx.set(userRef, {
        email,
        fullName,
        role,
        studentId,
        isActive: true,
        fcmTokens: [],
        authSyncStatus: 'pending',
        authSyncError: null,
        lastAccessChangeAt: now,
        lastAccessChangeBy: adminCtx.uid,
        lastAccessChangeReason: 'Création initiale du compte',
        createdAt: now,
        updatedAt: now,
      });

      if (studentRef) {
        tx.set(studentRef, {
          userId: uid,
          studentNumber,
          firstName,
          lastName,
          email,
          phone,
          program,
          academicYear,
          isActive: true,
          installmentAuthorizationStatus: 'not_authorized',
          installmentAuthUpdatedAt: null,
          installmentAuthUpdatedBy: null,
          installmentAuthReason: null,
          createdAt: now,
          updatedAt: now,
        });
      }

      if (nextAdminUids !== null) {
        tx.set(registryRef, {
          activeAdminUids: nextAdminUids,
          activeAdminCount: nextAdminUids.length,
          updatedAt: now,
        });
      }
    });
  } catch (firestoreErr: unknown) {
    // Compensation : suppression du compte Auth fraîchement créé
    try {
      await auth.deleteUser(uid);
    } catch (compErr: unknown) {
      logger.error(
        'CRITICAL orphanAuthUid: échec de compensation auth.deleteUser après échec Firestore',
        { orphanAuthUid: uid, email, compErr, firestoreErr },
      );
    }
    if (firestoreErr instanceof HttpsError) {
      throw firestoreErr;
    }
    logger.error('createUserAccount: échec transaction Firestore', {
      uid,
      firestoreErr,
    });
    throw new HttpsError(
      'internal',
      'Échec de création des données Firestore (compte Auth compensé).',
    );
  }

  // Étape 3 : activation Firebase Auth (disabled: false)
  let authSyncStatus: 'synced' | 'failed' = 'synced';
  let authSyncError: string | null = null;
  try {
    await auth.updateUser(uid, { disabled: false });
    await db.collection(COLLECTIONS.users).doc(uid).update({
      authSyncStatus: 'synced',
      authSyncError: null,
      updatedAt: FieldValue.serverTimestamp(),
    });
  } catch (authEnableErr: unknown) {
    authSyncStatus = 'failed';
    authSyncError =
      authEnableErr instanceof Error
        ? authEnableErr.message.slice(0, 300)
        : 'Échec activation Firebase Auth';
    logger.error(
      'createUserAccount: compte Firestore créé mais échec activation Auth',
      { uid, authEnableErr },
    );
    await db.collection(COLLECTIONS.users).doc(uid).update({
      authSyncStatus: 'failed',
      authSyncError,
      updatedAt: FieldValue.serverTimestamp(),
    });
  }

  return {
    uid,
    studentId,
    role,
    authSyncStatus,
    authSyncError,
  };
});

/**
 * Contrôle les changements de rôle et d'activation/désactivation de compte :
 * - Interdit l'auto-modification (targetUid === callerUid)
 * - Protège le dernier administrateur actif via system_security/admin_registry
 * - Firestore est mis à jour en premier (fail-closed) puis Auth est synchronisé
 */
export const manageUserAccess = onCall(async (request) => {
  const adminCtx = await assertActiveAdmin(request);
  const payload = assertRecord(request.data);

  const targetUid = assertValidId(payload.targetUid, 'targetUid');
  if (targetUid === adminCtx.uid) {
    throw new HttpsError(
      'failed-precondition',
      'Un administrateur ne peut pas modifier son propre rôle ni désactiver son propre compte.',
    );
  }

  const reason = assertNonEmptyString(payload.reason, 'reason', 300);
  const hasNewRole = payload.role !== undefined && payload.role !== null;
  const hasNewIsActive =
    payload.isActive !== undefined && payload.isActive !== null;

  if (!hasNewRole && !hasNewIsActive) {
    throw new HttpsError(
      'invalid-argument',
      'Spécifiez au moins role ou isActive à modifier.',
    );
  }

  const requestedRole = hasNewRole ? assertUserRole(payload.role, 'role') : null;
  const requestedIsActive = hasNewIsActive
    ? assertBoolean(payload.isActive, 'isActive')
    : null;
  const requestedStudentId =
    payload.studentId !== undefined && payload.studentId !== null
      ? assertValidId(payload.studentId, 'studentId')
      : null;

  const db = getFirestore();
  const auth = getAuth();

  let finalRole: UserRole = 'student';
  let finalIsActive = true;

  // Étape 1 : transaction Firestore (verrou atomique sur system_security/admin_registry)
  await db.runTransaction(async (tx) => {
    const userRef = db.collection(COLLECTIONS.users).doc(targetUid);
    const registryRef = db
      .collection(COLLECTIONS.systemSecurity)
      .doc(ADMIN_REGISTRY_DOC_ID);

    const [userSnap, registrySnap] = await Promise.all([
      tx.get(userRef),
      tx.get(registryRef),
    ]);

    if (!userSnap.exists) {
      throw new HttpsError('not-found', 'Utilisateur cible introuvable.');
    }

    const userData = userSnap.data()!;
    const currentRole = userData.role as UserRole;
    const currentIsActive = userData.isActive === true;
    const currentStudentId =
      typeof userData.studentId === 'string' ? userData.studentId : null;

    finalRole = requestedRole ?? currentRole;
    finalIsActive = requestedIsActive ?? currentIsActive;

    let finalStudentId: string | null;
    let studentRefToSync: FirebaseFirestore.DocumentReference | null = null;
    if (finalRole === 'admin') {
      finalStudentId = null;
    } else {
      finalStudentId = requestedStudentId ?? currentStudentId;
      if (!finalStudentId) {
        throw new HttpsError(
          'failed-precondition',
          'Un studentId existant est requis pour attribuer le rôle student.',
        );
      }
      const studentRef = db
        .collection(COLLECTIONS.students)
        .doc(finalStudentId);
      const studentSnap = await tx.get(studentRef);
      if (!studentSnap.exists) {
        throw new HttpsError(
          'not-found',
          'La fiche étudiant associée est introuvable.',
        );
      }
      studentRefToSync = studentRef;
    }

    // Lecture du registre atomique des administrateurs actifs.
    // Si le registre n'existe pas encore (ex. environnement fraîchement initialisé),
    // on le reconstruit de façon exhaustive depuis users avant toute écriture.
    let currentActiveAdmins: string[];
    if (registrySnap.exists) {
      currentActiveAdmins =
        (registrySnap.data()?.activeAdminUids as string[] | undefined) ?? [];
    } else {
      const activeAdminsSnap = await tx.get(
        db
          .collection(COLLECTIONS.users)
          .where('role', '==', 'admin')
          .where('isActive', '==', true),
      );
      currentActiveAdmins = activeAdminsSnap.docs.map((doc) => doc.id);
      if (!currentActiveAdmins.includes(adminCtx.uid)) {
        currentActiveAdmins.push(adminCtx.uid);
      }
    }

    const adminSet = new Set<string>(currentActiveAdmins);
    if (currentRole === 'admin' && currentIsActive) {
      adminSet.add(targetUid);
    }

    const wasActiveAdmin = currentRole === 'admin' && currentIsActive;
    const willBeActiveAdmin = finalRole === 'admin' && finalIsActive;

    if (wasActiveAdmin && !willBeActiveAdmin) {
      adminSet.delete(targetUid);
      if (adminSet.size < 1) {
        throw new HttpsError(
          'failed-precondition',
          'Impossible de désactiver ou rétrograder le dernier administrateur actif.',
        );
      }
    } else if (!wasActiveAdmin && willBeActiveAdmin) {
      adminSet.add(targetUid);
    }

    const now = FieldValue.serverTimestamp();
    tx.update(userRef, {
      role: finalRole,
      studentId: finalStudentId,
      isActive: finalIsActive,
      authSyncStatus: 'pending',
      authSyncError: null,
      lastAccessChangeAt: now,
      lastAccessChangeBy: adminCtx.uid,
      lastAccessChangeReason: reason,
      updatedAt: now,
    });

    // Synchronise students/{studentId}.isActive avec users/{uid}.isActive
    if (studentRefToSync && finalIsActive !== currentIsActive) {
      tx.update(studentRefToSync, {
        isActive: finalIsActive,
        updatedAt: now,
      });
    }

    if (wasActiveAdmin !== willBeActiveAdmin || !registrySnap.exists) {
      const updatedUids = Array.from(adminSet);
      tx.set(registryRef, {
        activeAdminUids: updatedUids,
        activeAdminCount: updatedUids.length,
        updatedAt: now,
      });
    }
  });

  // Étape 2 : synchronisation Auth (fail-closed : on ne revient pas en arrière sur Firestore)
  let authSyncStatus: 'synced' | 'failed' = 'synced';
  let authSyncError: string | null = null;
  try {
    await auth.updateUser(targetUid, { disabled: !finalIsActive });
    if (!finalIsActive) {
      await auth.revokeRefreshTokens(targetUid);
    }
    await db.collection(COLLECTIONS.users).doc(targetUid).update({
      authSyncStatus: 'synced',
      authSyncError: null,
      updatedAt: FieldValue.serverTimestamp(),
    });
  } catch (authErr: unknown) {
    authSyncStatus = 'failed';
    authSyncError =
      authErr instanceof Error
        ? authErr.message.slice(0, 300)
        : 'Échec de synchronisation Firebase Auth';
    logger.error(
      'manageUserAccess: Firestore mis à jour mais échec synchro Firebase Auth',
      { targetUid, finalIsActive, authErr },
    );
    await db.collection(COLLECTIONS.users).doc(targetUid).update({
      authSyncStatus: 'failed',
      authSyncError,
      updatedAt: FieldValue.serverTimestamp(),
    });
  }

  return {
    targetUid,
    role: finalRole,
    isActive: finalIsActive,
    authSyncStatus,
    authSyncError,
  };
});

/**
 * Reprise idempotente de synchronisation Firebase Auth depuis la source de vérité Firestore.
 */
export const syncUserAuthState = onCall(async (request) => {
  await assertActiveAdmin(request);
  const payload = assertRecord(request.data);
  const targetUid = assertValidId(payload.targetUid, 'targetUid');

  const db = getFirestore();
  const auth = getAuth();

  const userRef = db.collection(COLLECTIONS.users).doc(targetUid);
  const userSnap = await userRef.get();
  if (!userSnap.exists) {
    throw new HttpsError('not-found', 'Utilisateur introuvable dans Firestore.');
  }

  const isActive = userSnap.data()?.isActive === true;

  try {
    await auth.updateUser(targetUid, { disabled: !isActive });
    if (!isActive) {
      await auth.revokeRefreshTokens(targetUid);
    }
    await userRef.update({
      authSyncStatus: 'synced',
      authSyncError: null,
      updatedAt: FieldValue.serverTimestamp(),
    });
  } catch (err: unknown) {
    const msg =
      err instanceof Error ? err.message.slice(0, 300) : 'Erreur synchro Auth';
    await userRef.update({
      authSyncStatus: 'failed',
      authSyncError: msg,
      updatedAt: FieldValue.serverTimestamp(),
    });
    throw new HttpsError(
      'internal',
      `Échec de resynchronisation Auth : ${msg}`,
    );
  }

  return {
    targetUid,
    isActive,
    authSyncStatus: 'synced',
  };
});

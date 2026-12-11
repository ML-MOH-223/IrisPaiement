#!/usr/bin/env node
/**
 * Script d'administration local ScolaPay :
 * Remplace l'adresse e-mail d'un administrateur Firebase Authentication
 * et synchronise uniquement le champ `email` de `users/{uid}` dans Firestore,
 * tout en conservant exactement le même UID, le mot de passe et les sessions.
 *
 * Mode simulation (DRY-RUN) par défaut : aucune écriture sans `--apply`.
 */

import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const EXPECTED_PROJECT_ID = 'scolapay-86da7';
const DEFAULT_UID = 'FkDI5wjil6Rj7k3Ard5YcsIMU2e2';
const DEFAULT_OLD_EMAIL = 'admin@scolapay.fr';
const DEFAULT_NEW_EMAIL = 'madtraoreodc@gmail.com';

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

function parseArgs(argv) {
  const options = {
    uid: DEFAULT_UID,
    oldEmail: DEFAULT_OLD_EMAIL,
    newEmail: DEFAULT_NEW_EMAIL,
    apply: false,
  };

  for (const arg of argv) {
    if (arg === '--apply') {
      options.apply = true;
    } else if (arg.startsWith('--uid=')) {
      options.uid = arg.slice('--uid='.length).trim();
    } else if (arg.startsWith('--old-email=')) {
      options.oldEmail = arg.slice('--old-email='.length).trim();
    } else if (arg.startsWith('--new-email=')) {
      options.newEmail = arg.slice('--new-email='.length).trim();
    } else if (arg === '--help' || arg === '-h') {
      printUsage();
      process.exit(0);
    } else {
      throw new Error(`Argument inconnu : ${arg}`);
    }
  }

  return options;
}

function printUsage() {
  console.log(
    [
      'Usage :',
      '  node functions/scripts/update_admin_email.mjs [--uid=<UID>] [--old-email=<EMAIL>] [--new-email=<EMAIL>] [--apply]',
      '',
      'Par défaut : mode simulation (aucune modification réelle).',
      'Ajoutez --apply pour exécuter réellement la mise à jour.',
    ].join('\n'),
  );
}

function normalizeEmail(value) {
  return value.trim().toLowerCase();
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const uid = opts.uid.trim();
  const oldEmail = normalizeEmail(opts.oldEmail);
  const newEmail = normalizeEmail(opts.newEmail);

  if (!uid || uid.length > 128) {
    throw new Error('UID invalide.');
  }
  if (!EMAIL_REGEX.test(oldEmail)) {
    throw new Error(`Ancienne adresse e-mail invalide : ${oldEmail}`);
  }
  if (!EMAIL_REGEX.test(newEmail)) {
    throw new Error(`Nouvelle adresse e-mail invalide : ${newEmail}`);
  }
  if (oldEmail === newEmail) {
    throw new Error(
      'L’ancienne et la nouvelle adresse e-mail sont identiques.',
    );
  }

  // Empêche toute connexion accidentelle vers les émulateurs locaux.
  if (
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.FIRESTORE_EMULATOR_HOST
  ) {
    throw new Error(
      'Variables d’émulateur détectées (FIREBASE_AUTH_EMULATOR_HOST / FIRESTORE_EMULATOR_HOST). ' +
        'Désactivez-les pour cibler exclusivement le projet Cloud scolapay-86da7.',
    );
  }

  console.log('=== ScolaPay — Changement d’adresse e-mail administrateur ===');
  console.log(`Projet Firebase ciblé : ${EXPECTED_PROJECT_ID}`);
  console.log(
    `Mode                  : ${opts.apply ? 'EXÉCUTION RÉELLE (--apply)' : 'SIMULATION (dry-run, aucune écriture)'}`,
  );
  console.log(`UID conservé          : ${uid}`);
  console.log(`Ancienne adresse      : ${oldEmail}`);
  console.log(`Nouvelle adresse      : ${newEmail}`);
  console.log('');

  const app = initializeApp({
    credential: applicationDefault(),
    projectId: EXPECTED_PROJECT_ID,
  });

  if (app.options.projectId !== EXPECTED_PROJECT_ID) {
    throw new Error(
      `Projet initialisé inattendu (${app.options.projectId}). Attendu : ${EXPECTED_PROJECT_ID}.`,
    );
  }

  const auth = getAuth(app);
  const db = getFirestore(app);

  // 1. Vérifier que l'UID existe dans Firebase Auth et correspond à l'ancienne adresse
  let authUser;
  try {
    authUser = await auth.getUser(uid);
  } catch (err) {
    const code = err && typeof err === 'object' ? err.code : undefined;
    if (code === 'auth/user-not-found') {
      throw new Error(
        `Compte Firebase Authentication introuvable pour l’UID ${uid} sur ${EXPECTED_PROJECT_ID}.`,
      );
    }
    throw err;
  }

  const currentAuthEmail = normalizeEmail(authUser.email ?? '');
  if (currentAuthEmail !== oldEmail) {
    throw new Error(
      `L’adresse actuelle dans Firebase Authentication (${currentAuthEmail || '(vide)'}) ` +
        `ne correspond pas à l’ancienne adresse attendue (${oldEmail}). Opération annulée.`,
    );
  }
  console.log('[OK] Compte Firebase Authentication trouvé et e-mail actuel vérifié.');

  // 2. Vérifier que la nouvelle adresse n'est pas déjà utilisée par un autre compte
  try {
    const conflictUser = await auth.getUserByEmail(newEmail);
    throw new Error(
      `La nouvelle adresse ${newEmail} est déjà utilisée par le compte UID=${conflictUser.uid}. Opération annulée.`,
    );
  } catch (err) {
    const code = err && typeof err === 'object' ? err.code : undefined;
    if (code !== 'auth/user-not-found') {
      throw err;
    }
  }
  console.log('[OK] La nouvelle adresse e-mail est disponible dans Firebase Authentication.');

  // 3. Vérifier le document Firestore users/{uid} (existe, role === 'admin', isActive === true)
  const userDocRef = db.collection('users').doc(uid);
  const userSnap = await userDocRef.get();
  if (!userSnap.exists) {
    throw new Error(
      `Document Firestore users/${uid} introuvable sur ${EXPECTED_PROJECT_ID}. Opération annulée.`,
    );
  }

  const userData = userSnap.data() ?? {};
  if (userData.role !== 'admin') {
    throw new Error(
      `Le document users/${uid} a role="${String(userData.role)}" (attendu : "admin"). Opération annulée.`,
    );
  }
  if (userData.isActive !== true) {
    throw new Error(
      `Le document users/${uid} a isActive=${String(userData.isActive)} (attendu : true). Opération annulée.`,
    );
  }
  console.log(
    `[OK] Document Firestore users/${uid} vérifié (role: "admin", isActive: true, email actuel: "${String(userData.email ?? '')}").`,
  );

  // Mode simulation par défaut : arrêt avant toute écriture
  if (!opts.apply) {
    console.log('');
    console.log('--- RÉSULTAT SIMULATION (AUCUNE MODIFICATION EFFECTUÉE) ---');
    console.log(`1. Firebase Auth : updateUser("${uid}", { email: "${newEmail}" })`);
    console.log(`2. Firestore     : users/${uid}.update({ email: "${newEmail}" })`);
    console.log('   - UID conservé, mot de passe inchangé, sessions non révoquées.');
    console.log('   - Tous les autres champs Firestore conservés à l’identique.');
    console.log('');
    console.log('Relancez avec --apply pour effectuer réellement cette opération.');
    return;
  }

  // 4. Exécution réelle : mise à jour Firebase Auth uniquement sur `email`
  console.log('');
  console.log('[1/2] Mise à jour de l’adresse e-mail dans Firebase Authentication...');
  await auth.updateUser(uid, { email: newEmail });
  console.log('[OK] Adresse e-mail mise à jour dans Firebase Authentication (UID, mot de passe et sessions inchangés).');

  // 5. Synchronisation Firestore uniquement sur `email`, avec compensation en cas d'échec
  console.log(`[2/2] Mise à jour du champ email dans Firestore users/${uid}...`);
  try {
    await userDocRef.update({ email: newEmail });
    console.log(`[OK] Champ email mis à jour dans Firestore users/${uid}.`);
    console.log('');
    console.log('=== OPÉRATION TERMINÉE AVEC SUCCÈS ===');
  } catch (firestoreErr) {
    console.error(
      `[ERREUR] Échec de la mise à jour Firestore users/${uid} :`,
      firestoreErr instanceof Error ? firestoreErr.message : String(firestoreErr),
    );
    console.error(
      `[COMPENSATION] Tentative de restauration de l’ancienne adresse (${currentAuthEmail}) dans Firebase Authentication...`,
    );
    try {
      await auth.updateUser(uid, { email: currentAuthEmail });
      console.error(
        `[COMPENSATION RÉUSSIE] L’ancienne adresse (${currentAuthEmail}) a été restaurée dans Firebase Authentication. Aucune désynchronisation.`,
      );
    } catch (rollbackErr) {
      console.error(
        `[COMPENSATION ÉCHOUÉE] Impossible de restaurer automatiquement ${currentAuthEmail} dans Firebase Authentication :`,
        rollbackErr instanceof Error ? rollbackErr.message : String(rollbackErr),
      );
      console.error(
        `ACTION MANUELLE REQUISE : Auth contient "${newEmail}" mais Firestore users/${uid} n’a pas été mis à jour.`,
      );
    }
    process.exitCode = 1;
  }
}

main().catch((err) => {
  console.error(
    '[ÉCHEC]',
    err instanceof Error ? err.message : String(err),
  );
  process.exit(1);
});

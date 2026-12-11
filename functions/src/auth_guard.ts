import { getFirestore } from 'firebase-admin/firestore';
import { CallableRequest, HttpsError } from 'firebase-functions/v2/https';
import { COLLECTIONS } from './config';

export interface ActiveAdminContext {
  uid: string;
  email: string;
  fullName: string;
}

/**
 * Vérifie en temps réel que l'appelant est authentifié ET possède un document
 * `users/{uid}` actif avec `role == 'admin'`.
 */
export async function assertActiveAdmin(
  request: CallableRequest<unknown>,
): Promise<ActiveAdminContext> {
  if (!request.auth) {
    throw new HttpsError(
      'unauthenticated',
      'Authentification requise pour effectuer cette opération.',
    );
  }

  const uid = request.auth.uid;
  const db = getFirestore();
  const userSnap = await db.collection(COLLECTIONS.users).doc(uid).get();

  if (!userSnap.exists) {
    throw new HttpsError(
      'permission-denied',
      'Profil utilisateur introuvable.',
    );
  }

  const data = userSnap.data();
  if (!data || data.isActive !== true || data.role !== 'admin') {
    throw new HttpsError(
      'permission-denied',
      'Accès réservé aux administrateurs actifs.',
    );
  }

  return {
    uid,
    email: typeof data.email === 'string' ? data.email : '',
    fullName: typeof data.fullName === 'string' ? data.fullName : 'Administrateur',
  };
}

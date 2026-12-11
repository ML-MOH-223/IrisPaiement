import { Timestamp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import {
  MAX_AMOUNT_CENTS,
  PAYMENT_METHODS,
  PaymentMethod,
  SCHOOL_TIMEZONE,
  UserRole,
} from './config';

const VALID_ID_REGEX = /^[a-zA-Z0-9._:-]+$/;
const VALID_EMAIL_REGEX = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;
const VALID_DATE_KEY_REGEX = /^(\d{4})-(\d{2})-(\d{2})$/;

export function assertRecord(
  data: unknown,
  label = 'Requête',
): Record<string, unknown> {
  if (typeof data !== 'object' || data === null || Array.isArray(data)) {
    throw new HttpsError('invalid-argument', `${label} invalide.`);
  }
  return data as Record<string, unknown>;
}

export function assertNonEmptyString(
  value: unknown,
  field: string,
  maxLen: number,
): string {
  if (typeof value !== 'string') {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit être une chaîne de caractères.`,
    );
  }
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed.length > maxLen) {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit contenir entre 1 et ${maxLen} caractères.`,
    );
  }
  return trimmed;
}

export function normalizeOptionalString(
  value: unknown,
  field: string,
  maxLen: number,
): string | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value !== 'string') {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit être une chaîne de caractères ou null.`,
    );
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    return null;
  }
  if (trimmed.length > maxLen) {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} ne doit pas dépasser ${maxLen} caractères.`,
    );
  }
  return trimmed;
}

export function assertValidId(value: unknown, field: string): string {
  const str = assertNonEmptyString(value, field, 128);
  if (str === '.' || str.includes('..') || !VALID_ID_REGEX.test(str)) {
    throw new HttpsError(
      'invalid-argument',
      `Identifiant invalide pour ${field}.`,
    );
  }
  return str;
}

export function normalizeOptionalId(
  value: unknown,
  field: string,
): string | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value === 'string' && value.trim().length === 0) {
    return null;
  }
  return assertValidId(value, field);
}

export function assertValidEmail(value: unknown, field = 'email'): string {
  const email = assertNonEmptyString(value, field, 254).toLowerCase();
  if (!VALID_EMAIL_REGEX.test(email)) {
    throw new HttpsError(
      'invalid-argument',
      `Adresse e-mail invalide pour ${field}.`,
    );
  }
  return email;
}

export function assertUserRole(value: unknown, field = 'role'): UserRole {
  if (value !== 'admin' && value !== 'student') {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit être 'admin' ou 'student'.`,
    );
  }
  return value;
}

export function assertPositiveCents(
  value: unknown,
  field = 'amountCents',
): number {
  if (
    typeof value !== 'number' ||
    !Number.isInteger(value) ||
    value <= 0 ||
    value > MAX_AMOUNT_CENTS
  ) {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit être un entier strictement positif en centimes d'euros (<= ${MAX_AMOUNT_CENTS}).`,
    );
  }
  return value;
}

export function assertIntInRange(
  value: unknown,
  field: string,
  min: number,
  max: number,
): number {
  if (
    typeof value !== 'number' ||
    !Number.isInteger(value) ||
    value < min ||
    value > max
  ) {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit être un entier compris entre ${min} et ${max}.`,
    );
  }
  return value;
}

export function assertPaymentMethod(
  value: unknown,
  field = 'method',
): PaymentMethod {
  if (
    typeof value !== 'string' ||
    !(PAYMENT_METHODS as readonly string[]).includes(value)
  ) {
    throw new HttpsError(
      'invalid-argument',
      `Mode de paiement invalide pour ${field}.`,
    );
  }
  return value as PaymentMethod;
}

export function assertBoolean(value: unknown, field: string): boolean {
  if (typeof value !== 'boolean') {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit être un booléen.`,
    );
  }
  return value;
}

export function assertTimestampMillis(
  value: unknown,
  field: string,
): number {
  if (
    typeof value !== 'number' ||
    !Number.isFinite(value) ||
    !Number.isInteger(value) ||
    value <= 0
  ) {
    throw new HttpsError(
      'invalid-argument',
      `Date invalide (millisecondes attendues) pour ${field}.`,
    );
  }
  return value;
}

/**
 * Valide une clé de date calendaire stricte 'YYYY-MM-DD' (ex. '2026-11-15').
 */
export function assertDateKey(value: unknown, field: string): string {
  const raw = assertNonEmptyString(value, field, 10);
  const match = VALID_DATE_KEY_REGEX.exec(raw);
  if (!match) {
    throw new HttpsError(
      'invalid-argument',
      `Le champ ${field} doit respecter le format AAAA-MM-JJ.`,
    );
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (year < 2020 || year > 2040 || month < 1 || month > 12 || day < 1 || day > 31) {
    throw new HttpsError(
      'invalid-argument',
      `Date calendaire hors plage pour ${field}.`,
    );
  }
  const probe = new Date(Date.UTC(year, month - 1, day));
  if (
    probe.getUTCFullYear() !== year ||
    probe.getUTCMonth() !== month - 1 ||
    probe.getUTCDate() !== day
  ) {
    throw new HttpsError(
      'invalid-argument',
      `Date calendaire invalide pour ${field}.`,
    );
  }
  return raw;
}

/**
 * Convertit 'YYYY-MM-DD' en Timestamp Firestore fixé à 12:00:00 UTC afin que le jour
 * calendaire reste identique quel que soit le fuseau d'affichage (y compris Europe/Paris).
 */
export function dateKeyToTimestamp(dateKey: string): Timestamp {
  const [y, m, d] = dateKey.split('-').map(Number);
  return Timestamp.fromDate(new Date(Date.UTC(y, m - 1, d, 12, 0, 0, 0)));
}

/**
 * Formate 'YYYY-MM-DD' en 'JJ/MM/AAAA' pour les libellés français.
 */
export function formatDateKeyFr(dateKey: string): string {
  const [y, m, d] = dateKey.split('-');
  return `${d}/${m}/${y}`;
}

/**
 * Retourne la date calendaire 'YYYY-MM-DD' d'un instant dans le fuseau officiel de l'école.
 */
export function getDateKeyInTimezone(
  date: Date,
  timeZone: string = SCHOOL_TIMEZONE,
): string {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date);

  const year = parts.find((p) => p.type === 'year')?.value ?? '1970';
  const month = parts.find((p) => p.type === 'month')?.value ?? '01';
  const day = parts.find((p) => p.type === 'day')?.value ?? '01';
  return `${year}-${month}-${day}`;
}

/**
 * Nombre exact de jours calendaires entre `fromDateKey` et `toDateKey` (`to - from`).
 * Ex. from='2026-10-10', to='2026-10-15' => +5 (J-5).
 *     from='2026-10-16', to='2026-10-15' => -1 (1 jour de retard).
 */
export function diffCalendarDays(
  fromDateKey: string,
  toDateKey: string,
): number {
  const [y1, m1, d1] = fromDateKey.split('-').map(Number);
  const [y2, m2, d2] = toDateKey.split('-').map(Number);
  const utc1 = Date.UTC(y1, m1 - 1, d1);
  const utc2 = Date.UTC(y2, m2 - 1, d2);
  return Math.round((utc2 - utc1) / 86_400_000);
}

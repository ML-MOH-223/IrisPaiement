export const REGION = 'europe-west1';
export const SCHOOL_TIMEZONE = 'Europe/Paris';
export const CURRENCY = 'EUR' as const;
export const MAX_AMOUNT_CENTS = 100_000_000; // 1 000 000,00 €
export const MIN_INSTALLMENTS_ON_CREATE = 2;
export const MAX_INSTALLMENTS_PER_PLAN = 24;

export const COLLECTIONS = {
  users: 'users',
  students: 'students',
  authorizationLogs: 'authorization_logs',
  tuitionFees: 'tuition_fees',
  lifecycleLogs: 'lifecycle_logs',
  installmentPlans: 'installment_plans',
  installmentPlanHistory: 'history',
  installments: 'installments',
  installmentNotificationDispatches: 'installment_notification_dispatches',
  payments: 'payments',
  receipts: 'receipts',
  notifications: 'notifications',
  systemSecurity: 'system_security',
} as const;

export const ADMIN_REGISTRY_DOC_ID = 'admin_registry';

export const PAYMENT_METHODS = [
  'bank_transfer',
  'card',
  'cash',
  'check',
  'other',
] as const;

export type PaymentMethod = (typeof PAYMENT_METHODS)[number];
export type UserRole = 'admin' | 'student';
export type PaymentStatus = 'validated' | 'cancelled';
export type ReceiptStatus = 'pending' | 'ready' | 'failed' | 'voided';
export type AuthSyncStatus = 'synced' | 'pending' | 'failed';
export type InstallmentAuthorizationStatus =
  | 'not_authorized'
  | 'authorized'
  | 'refused';
export type InstallmentPlanStatus =
  | 'active'
  | 'suspended'
  | 'completed'
  | 'closed';
export type InstallmentStatus = 'pending' | 'partial' | 'paid' | 'superseded';
export type NotificationType =
  | 'payment_recorded'
  | 'payment_cancelled'
  | 'receipt_ready'
  | 'payment_reminder'
  | 'installment_upcoming'
  | 'installment_due_today'
  | 'installment_overdue'
  | 'installment_plan_updated';

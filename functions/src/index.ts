import { initializeApp } from 'firebase-admin/app';
import { setGlobalOptions } from 'firebase-functions/v2';
import { REGION } from './config';

initializeApp({
  storageBucket:
    process.env.STORAGE_BUCKET ?? 'scolapay-86da7.firebasestorage.app',
});

setGlobalOptions({
  region: REGION,
  maxInstances: 10,
  timeoutSeconds: 60,
});

export {
  createUserAccount,
  manageUserAccess,
  syncUserAuthState,
} from './users_functions';
export { setTuitionFeeArchiveState } from './tuition_functions';
export {
  cancelPayment,
  recordPayment,
  retryReceiptGeneration,
} from './payments_functions';
export { sendPaymentReminder } from './notifications_service';
export {
  createInstallmentPlan,
  setInstallmentPlanStatus,
  setStudentInstallmentAuthorization,
  updateInstallmentPlan,
} from './installment_functions';
export {
  sendScheduledInstallmentReminders,
  syncMyPaymentAlerts,
  triggerInstallmentRemindersCheck,
} from './installment_reminders';

/// Constantes globales Firebase et métier de ScolaPay.
abstract final class FirestoreCollections {
  static const String users = 'users';
  static const String students = 'students';
  static const String authorizationLogs = 'authorization_logs';
  static const String tuitionFees = 'tuition_fees';
  static const String lifecycleLogs = 'lifecycle_logs';
  static const String installmentPlans = 'installment_plans';
  static const String installmentPlanHistory = 'history';
  static const String installments = 'installments';
  static const String payments = 'payments';
  static const String receipts = 'receipts';
  static const String notifications = 'notifications';
  static const String systemSecurity = 'system_security';
}

abstract final class AppConstants {
  static const String appName = 'ScolaPay';
  static const String currency = 'EUR';
  static const String currencySymbol = '€';
  static const int maxAmountCents = 100000000; // 1 000 000,00 €
  static const int minInstallmentsOnCreate = 2;
  static const int maxInstallmentsPerPlan = 24;
  static const String functionsRegion = 'europe-west1';
  static const String defaultAcademicYear = '2026-2027';

  /// Active les appels Cloud Functions (plan Blaze / émulateurs).
  /// À `false` (par défaut pour tester sur le plan gratuit Spark), les opérations
  /// Admin s'exécutent directement en transactions Firestore atomiques sécurisées par `firestore.rules`.
  static const bool useCloudFunctions = bool.fromEnvironment(
    'USE_CLOUD_FUNCTIONS',
    defaultValue: false,
  );
}

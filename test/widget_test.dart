import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/app.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/domain/auth_repository.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/notifications/data/fcm_service.dart';
import 'package:scolapay/features/notifications/domain/app_notification.dart';
import 'package:scolapay/features/notifications/domain/notification_repository.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

void main() {
  testWidgets(
    'Redirige un utilisateur non connecté vers l’écran de connexion ScolaPay',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.unauthenticated,
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ScolaPay'), findsOneWidget);
      expect(find.text('Adresse e-mail'), findsOneWidget);
      expect(find.text('Mot de passe'), findsOneWidget);
      expect(find.text('Se connecter'), findsOneWidget);
      expect(find.text('Mot de passe oublié ?'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Affiche sans débordement l’écran de connexion mobile Étudiant organique sur téléphone (375x812)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(false),
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.unauthenticated,
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ScolaPay'), findsOneWidget);
      expect(find.text('Connectez-vous\nà votre espace'), findsOneWidget);
      expect(find.text('Adresse e-mail'), findsOneWidget);
      expect(find.text('Mot de passe'), findsOneWidget);
      expect(find.text('Se connecter'), findsOneWidget);
      expect(find.text('Mot de passe oublié ?'), findsOneWidget);

      // Vérifie le bouton œil arrondi séparé
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Redirige un étudiant authentifié vers son tableau de bord Étudiant',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 9, 1);
      final AppUser studentUser = AppUser(
        uid: 'stu-uid-1',
        email: 'paul@scolapay.fr',
        fullName: 'Paul Martin',
        role: UserRole.student,
        studentId: 'stu-1',
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.authenticatedStudent,
            ),
            currentUserProvider.overrideWith(
              (Ref ref) => Stream<AppUser?>.value(studentUser),
            ),
            currentStudentProfileProvider.overrideWith(
              (Ref ref) => Stream<Student?>.value(null),
            ),
            currentStudentTuitionFeesProvider.overrideWith(
              (Ref ref) => Stream<List<TuitionFee>>.value(const <TuitionFee>[]),
            ),
            currentStudentPaymentsProvider.overrideWith(
              (Ref ref) => Stream<List<Payment>>.value(const <Payment>[]),
            ),
            currentStudentReceiptsProvider.overrideWith(
              (Ref ref) => Stream<List<Receipt>>.value(const <Receipt>[]),
            ),
            currentStudentInstallmentPlansProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentPlan>>.value(const <InstallmentPlan>[]),
            ),
            currentStudentInstallmentsProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentItem>>.value(const <InstallmentItem>[]),
            ),
            currentUserNotificationsProvider.overrideWith(
              (Ref ref) => Stream<List<AppNotification>>.value(
                const <AppNotification>[],
              ),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reste à payer'), findsOneWidget);
      expect(find.text('Mes frais'), findsOneWidget);
      expect(find.text('Reçus'), findsOneWidget);
    },
  );

  testWidgets(
    'Redirige un administrateur authentifié vers son tableau de bord Administration',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 9, 1);
      final AppUser adminUser = AppUser(
        uid: 'admin-uid-1',
        email: 'admin@scolapay.fr',
        fullName: 'Alice Admin',
        role: UserRole.admin,
        studentId: null,
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(true),
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.authenticatedAdmin,
            ),
            currentUserProvider.overrideWith(
              (Ref ref) => Stream<AppUser?>.value(adminUser),
            ),
            allStudentsProvider.overrideWith(
              (Ref ref) => Stream<List<Student>>.value(const <Student>[]),
            ),
            allTuitionFeesProvider.overrideWith(
              (Ref ref) => Stream<List<TuitionFee>>.value(const <TuitionFee>[]),
            ),
            allPaymentsProvider.overrideWith(
              (Ref ref) => Stream<List<Payment>>.value(const <Payment>[]),
            ),
            allReceiptsProvider.overrideWith(
              (Ref ref) => Stream<List<Receipt>>.value(const <Receipt>[]),
            ),
            allUsersProvider.overrideWith(
              (Ref ref) => Stream<List<AppUser>>.value(<AppUser>[adminUser]),
            ),
            allInstallmentPlansProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentPlan>>.value(const <InstallmentPlan>[]),
            ),
            allInstallmentsProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentItem>>.value(const <InstallmentItem>[]),
            ),
            currentUserNotificationsProvider.overrideWith(
              (Ref ref) => Stream<List<AppNotification>>.value(
                const <AppNotification>[],
              ),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Administration ScolaPay'), findsOneWidget);
      expect(find.text('Nouveau paiement'), findsOneWidget);
      expect(find.text('Étudiants'), findsOneWidget);
    },
  );

  testWidgets(
    'Affiche sans débordement l’écran de connexion Web Administration diagonal en mode bureau (1280x800)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(true),
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.unauthenticated,
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ScolaPay'), findsOneWidget);
      expect(find.text('Bon retour.'), findsOneWidget);
      expect(find.text('Connexion'), findsOneWidget);
      expect(find.text('Se connecter'), findsOneWidget);
      expect(find.text('Mot de passe oublié ?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Affiche sans débordement les écrans Étudiant avec données réelles sur mobile (375x812)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final DateTime now = DateTime(2026, 10, 1);
      final AppUser studentUser = AppUser(
        uid: 'stu-uid-1',
        email: 'paul@scolapay.fr',
        fullName: 'Paul Martin',
        role: UserRole.student,
        studentId: 'stu-1',
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );
      final Student student = Student(
        id: 'stu-1',
        userId: 'stu-uid-1',
        studentNumber: 'ETU-2026-0001',
        firstName: 'Paul',
        lastName: 'Martin',
        email: 'paul@scolapay.fr',
        phone: '+33 6 12 34 56 78',
        program: 'Licence 2 Informatique',
        academicYear: '2026-2027',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final TuitionFee fee = TuitionFee(
        id: 'fee-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        label: 'Frais de scolarité annuels 2026-2027',
        academicYear: '2026-2027',
        totalAmountCents: 320000,
        paidAmountCents: 120000,
        currency: 'EUR',
        dueDate: DateTime(2026, 12, 15),
        isArchived: false,
        archivedAt: null,
        archivedBy: null,
        archiveReason: null,
        reactivatedAt: null,
        reactivatedBy: null,
        reactivationReason: null,
        reactivationCount: 0,
        createdBy: 'admin-uid-1',
        createdAt: now,
        updatedAt: now,
      );
      final Payment payment = Payment(
        id: 'pay-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        tuitionFeeId: 'fee-1',
        amountCents: 120000,
        currency: 'EUR',
        paidAt: now,
        method: PaymentMethod.bankTransfer,
        reference: 'VIR-2026-001',
        status: PaymentStatus.validated,
        notes: null,
        receiptId: 'rec-1',
        receiptStatus: ReceiptStatus.ready,
        recordedBy: 'admin-uid-1',
        cancelledAt: null,
        cancelledBy: null,
        cancellationReason: null,
        createdAt: now,
        updatedAt: now,
      );
      final Receipt receipt = Receipt(
        id: 'rec-1',
        receiptNumber: 'REC-2026-0001',
        paymentId: 'pay-1',
        paymentReference: 'VIR-2026-001',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        amountCents: 120000,
        currency: 'EUR',
        status: ReceiptStatus.ready,
        pdfStoragePath: 'receipts/stu-uid-1/rec-1.pdf',
        pdfUrl: null,
        generationAttempts: 1,
        lastError: null,
        generatedAt: now,
        voidedAt: null,
        voidedBy: null,
        voidReason: null,
        issuedAt: now,
        issuedBy: 'admin-uid-1',
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.authenticatedStudent,
            ),
            currentUserProvider.overrideWith(
              (Ref ref) => Stream<AppUser?>.value(studentUser),
            ),
            currentStudentProfileProvider.overrideWith(
              (Ref ref) => Stream<Student?>.value(student),
            ),
            currentStudentTuitionFeesProvider.overrideWith(
              (Ref ref) => Stream<List<TuitionFee>>.value(<TuitionFee>[fee]),
            ),
            currentStudentPaymentsProvider.overrideWith(
              (Ref ref) => Stream<List<Payment>>.value(<Payment>[payment]),
            ),
            currentStudentReceiptsProvider.overrideWith(
              (Ref ref) => Stream<List<Receipt>>.value(<Receipt>[receipt]),
            ),
            currentStudentInstallmentPlansProvider.overrideWith(
              (Ref ref) => Stream<List<InstallmentPlan>>.value(<InstallmentPlan>[
                InstallmentPlan(
                  id: 'plan-1',
                  studentId: 'stu-1',
                  studentUserId: 'stu-uid-1',
                  tuitionFeeId: 'fee-1',
                  feeLabel: 'Frais de scolarité annuels 2026-2027',
                  academicYear: '2026-2027',
                  currency: 'EUR',
                  feeTotalAmountCents: 320000,
                  initialFeePaidAmountCents: 0,
                  plannedAmountCents: 320000,
                  paidAmountCents: 120000,
                  installmentsCount: 2,
                  status: InstallmentPlanStatus.active,
                  version: 1,
                  notes: null,
                  suspendedAt: null,
                  suspendedBy: null,
                  suspensionReason: null,
                  closedAt: null,
                  closedBy: null,
                  closeReason: null,
                  createdBy: 'admin-uid-1',
                  updatedBy: 'admin-uid-1',
                  createdAt: now,
                  updatedAt: now,
                ),
              ]),
            ),
            currentStudentInstallmentsProvider.overrideWith(
              (Ref ref) => Stream<List<InstallmentItem>>.value(<InstallmentItem>[
                InstallmentItem(
                  id: 'inst-1',
                  planId: 'plan-1',
                  studentId: 'stu-1',
                  studentUserId: 'stu-uid-1',
                  tuitionFeeId: 'fee-1',
                  feeLabel: 'Frais de scolarité annuels 2026-2027',
                  planStatus: InstallmentPlanStatus.active,
                  sequenceNumber: 1,
                  label: 'Échéance 1 / 2',
                  amountCents: 120000,
                  paidAmountCents: 120000,
                  currency: 'EUR',
                  dueDate: DateTime(2026, 10, 15, 12),
                  dueDateKey: '2026-10-15',
                  status: InstallmentStatus.paid,
                  paidAt: now,
                  supersededAt: null,
                  supersededByVersion: null,
                  createdAt: now,
                  updatedAt: now,
                ),
                InstallmentItem(
                  id: 'inst-2',
                  planId: 'plan-1',
                  studentId: 'stu-1',
                  studentUserId: 'stu-uid-1',
                  tuitionFeeId: 'fee-1',
                  feeLabel: 'Frais de scolarité annuels 2026-2027',
                  planStatus: InstallmentPlanStatus.active,
                  sequenceNumber: 2,
                  label: 'Échéance 2 / 2',
                  amountCents: 200000,
                  paidAmountCents: 0,
                  currency: 'EUR',
                  dueDate: DateTime(2026, 12, 15, 12),
                  dueDateKey: '2026-12-15',
                  status: InstallmentStatus.pending,
                  paidAt: null,
                  supersededAt: null,
                  supersededByVersion: null,
                  createdAt: now,
                  updatedAt: now,
                ),
              ]),
            ),
            currentUserNotificationsProvider.overrideWith(
              (Ref ref) => Stream<List<AppNotification>>.value(
                const <AppNotification>[],
              ),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Parcours des 5 onglets étudiants
      await tester.tap(find.text('Mes frais'));
      await tester.pumpAndSettle();
      expect(find.text('Mes frais de scolarité'), findsOneWidget);

      await tester.tap(find.text('Échéancier'));
      await tester.pumpAndSettle();
      expect(find.text('Mon échéancier'), findsOneWidget);

      await tester.tap(find.text('Paiements'));
      await tester.pumpAndSettle();
      expect(find.text('Historique des paiements'), findsOneWidget);

      await tester.tap(find.text('Reçus'));
      await tester.pumpAndSettle();
      expect(find.text('Mes reçus'), findsOneWidget);

      // Ouvre le tiroir latéral moderne sur mobile et vérifie l'absence de débordement
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pumpAndSettle();
      expect(find.text('SCOLAPAY • EUR'), findsOneWidget);
      expect(find.text('Déconnexion'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Affiche sans débordement les écrans Administration avec barre latérale sur bureau (1280x800)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final DateTime now = DateTime(2026, 10, 1);
      final AppUser adminUser = AppUser(
        uid: 'admin-uid-1',
        email: 'admin@scolapay.fr',
        fullName: 'Alice Admin',
        role: UserRole.admin,
        studentId: null,
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );
      final Student student = Student(
        id: 'stu-1',
        userId: 'stu-uid-1',
        studentNumber: 'ETU-2026-0001',
        firstName: 'Paul',
        lastName: 'Martin',
        email: 'paul@scolapay.fr',
        phone: '+33 6 12 34 56 78',
        program: 'Licence 2 Informatique',
        academicYear: '2026-2027',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final TuitionFee fee = TuitionFee(
        id: 'fee-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        label: 'Frais de scolarité 2026-2027',
        academicYear: '2026-2027',
        totalAmountCents: 320000,
        paidAmountCents: 120000,
        currency: 'EUR',
        dueDate: DateTime(2026, 12, 15),
        isArchived: false,
        archivedAt: null,
        archivedBy: null,
        archiveReason: null,
        reactivatedAt: null,
        reactivatedBy: null,
        reactivationReason: null,
        reactivationCount: 0,
        createdBy: 'admin-uid-1',
        createdAt: now,
        updatedAt: now,
      );
      final Payment payment = Payment(
        id: 'pay-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        tuitionFeeId: 'fee-1',
        amountCents: 120000,
        currency: 'EUR',
        paidAt: now,
        method: PaymentMethod.card,
        reference: 'CB-2026-001',
        status: PaymentStatus.validated,
        notes: null,
        receiptId: 'rec-1',
        receiptStatus: ReceiptStatus.ready,
        recordedBy: 'admin-uid-1',
        cancelledAt: null,
        cancelledBy: null,
        cancellationReason: null,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(true),
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.authenticatedAdmin,
            ),
            currentUserProvider.overrideWith(
              (Ref ref) => Stream<AppUser?>.value(adminUser),
            ),
            allStudentsProvider.overrideWith(
              (Ref ref) => Stream<List<Student>>.value(<Student>[student]),
            ),
            allTuitionFeesProvider.overrideWith(
              (Ref ref) => Stream<List<TuitionFee>>.value(<TuitionFee>[fee]),
            ),
            allPaymentsProvider.overrideWith(
              (Ref ref) => Stream<List<Payment>>.value(<Payment>[payment]),
            ),
            allReceiptsProvider.overrideWith(
              (Ref ref) => Stream<List<Receipt>>.value(const <Receipt>[]),
            ),
            allUsersProvider.overrideWith(
              (Ref ref) => Stream<List<AppUser>>.value(<AppUser>[adminUser]),
            ),
            allInstallmentPlansProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentPlan>>.value(const <InstallmentPlan>[]),
            ),
            allInstallmentsProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentItem>>.value(const <InstallmentItem>[]),
            ),
            currentUserNotificationsProvider.overrideWith(
              (Ref ref) => Stream<List<AppNotification>>.value(
                const <AppNotification>[],
              ),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Parcours des 4 sections admin dans la barre latérale Web SaaS
      await tester.tap(find.text('Étudiants').first);
      await tester.pumpAndSettle();
      expect(find.text('Paul Martin'), findsOneWidget);

      await tester.tap(find.text('Paiements').first);
      await tester.pumpAndSettle();
      expect(find.text('CB-2026-001'), findsNothing); // Affiché avec préfixe Réf.
      expect(find.textContaining('CB-2026-001'), findsOneWidget);

      // Ouvre la modale modernisée « Nouveau paiement » et vérifie l'absence de débordement
      await tester.tap(find.text('Nouveau paiement').last);
      await tester.pumpAndSettle();
      expect(find.text('Enregistrer un paiement'), findsOneWidget);
      expect(find.text('Valider le paiement'), findsOneWidget);
      await tester.tap(find.text('Annuler').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Échéanciers').first);
      await tester.pumpAndSettle();
      expect(find.text('Plans (0)'), findsOneWidget);

      await tester.tap(find.text('Comptes').first);
      await tester.pumpAndSettle();
      expect(find.text('Comptes & Accès'), findsOneWidget);

      // Test du repli / déploiement de la barre latérale Web
      await tester.tap(find.byTooltip('Réduire le menu'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Déployer le menu'), findsOneWidget);
      await tester.tap(find.byTooltip('Déployer le menu'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Réduire le menu'), findsOneWidget);

      // Vérifie également le mode plein-viewport sans scroll en résolution portable (1280x720)
      tester.view.physicalSize = const Size(1280, 720);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accueil').first);
      await tester.pumpAndSettle();
      expect(find.text('Calendrier des encaissements'), findsOneWidget);
      expect(find.text('Répartition financière'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Bloque l’accès Administration sur mobile et affiche l’écran AdminWebOnlyScreen sans débordement (375x812)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final DateTime now = DateTime(2026, 10, 1);
      final AppUser adminUser = AppUser(
        uid: 'admin-uid-1',
        email: 'admin@scolapay.fr',
        fullName: 'Alice Directrice',
        role: UserRole.admin,
        studentId: null,
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(false),
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.adminWebOnlyBlocked,
            ),
            currentUserProvider.overrideWith(
              (Ref ref) => Stream<AppUser?>.value(adminUser),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Espace Administration réservé au Web'),
        findsOneWidget,
      );
      expect(find.text('admin@scolapay.fr'), findsOneWidget);
      expect(find.text('Se déconnecter'), findsOneWidget);
      expect(find.text('Administration ScolaPay'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Déconnecte automatiquement un administrateur qui tente de se connecter sur mobile et affiche l’avis sur LoginScreen',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final DateTime now = DateTime(2026, 10, 1);
      final AppUser adminUser = AppUser(
        uid: 'admin-uid-1',
        email: 'admin@scolapay.fr',
        fullName: 'Alice Directrice',
        role: UserRole.admin,
        studentId: null,
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );

      final _FakeAuthRepository fakeAuth = _FakeAuthRepository(
        profiles: <String, AppUser>{adminUser.uid: adminUser},
      );
      final _FakeNotificationRepository fakeNotif =
          _FakeNotificationRepository();
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(false),
            authRepositoryProvider.overrideWithValue(fakeAuth),
            fcmServiceProvider.overrideWithValue(
              FcmService(notificationRepository: fakeNotif),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );

      // L'application démarre sur mobile en état non connecté.
      fakeAuth.emitUid(null);
      await tester.pumpAndSettle();
      expect(find.text('Accédez à votre espace Étudiant.'), findsOneWidget);
      expect(
        find.text(
          'Application mobile étudiant • Administration réservée au Web',
        ),
        findsOneWidget,
      );

      // Un administrateur se connecte sur mobile : la session doit être rejetée
      // automatiquement et l'utilisateur renvoyé sur LoginScreen avec le message.
      fakeAuth.emitUid(adminUser.uid);
      await tester.pumpAndSettle();

      expect(fakeAuth.signOutCalls, 1);
      expect(find.text('Administration ScolaPay'), findsNothing);
      expect(find.text('Se connecter'), findsOneWidget);
      expect(find.text(adminWebOnlyNoticeMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Autorise un administrateur sur navigateur Web via le vrai authGateStatusProvider',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 10, 1);
      final AppUser adminUser = AppUser(
        uid: 'admin-uid-1',
        email: 'admin@scolapay.fr',
        fullName: 'Alice Directrice',
        role: UserRole.admin,
        studentId: null,
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );

      final _FakeAuthRepository fakeAuth = _FakeAuthRepository(
        profiles: <String, AppUser>{adminUser.uid: adminUser},
      );
      final _FakeNotificationRepository fakeNotif =
          _FakeNotificationRepository();
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(true),
            authRepositoryProvider.overrideWithValue(fakeAuth),
            fcmServiceProvider.overrideWithValue(
              FcmService(notificationRepository: fakeNotif),
            ),
            allStudentsProvider.overrideWith(
              (Ref ref) => Stream<List<Student>>.value(const <Student>[]),
            ),
            allTuitionFeesProvider.overrideWith(
              (Ref ref) => Stream<List<TuitionFee>>.value(const <TuitionFee>[]),
            ),
            allPaymentsProvider.overrideWith(
              (Ref ref) => Stream<List<Payment>>.value(const <Payment>[]),
            ),
            allReceiptsProvider.overrideWith(
              (Ref ref) => Stream<List<Receipt>>.value(const <Receipt>[]),
            ),
            allUsersProvider.overrideWith(
              (Ref ref) => Stream<List<AppUser>>.value(<AppUser>[adminUser]),
            ),
            allInstallmentPlansProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentPlan>>.value(const <InstallmentPlan>[]),
            ),
            allInstallmentsProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentItem>>.value(const <InstallmentItem>[]),
            ),
            currentUserNotificationsProvider.overrideWith(
              (Ref ref) => Stream<List<AppNotification>>.value(
                const <AppNotification>[],
              ),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );

      fakeAuth.emitUid(null);
      await tester.pumpAndSettle();
      expect(
        find.text('Accédez à votre espace Administration ou Étudiant.'),
        findsOneWidget,
      );

      fakeAuth.emitUid(adminUser.uid);
      await tester.pumpAndSettle();

      expect(fakeAuth.signOutCalls, 0);
      expect(find.text('Administration ScolaPay'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Modale Enregistrer un paiement refondue sans scroll avec échéancier actif (1280x720)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final DateTime now = DateTime(2026, 12, 10);
      final AppUser adminUser = AppUser(
        uid: 'admin-uid-1',
        email: 'admin@scolapay.fr',
        fullName: 'Alice Directrice',
        role: UserRole.admin,
        studentId: null,
        isActive: true,
        fcmTokens: const <String>[],
        authSyncStatus: AuthSyncStatus.synced,
        authSyncError: null,
        lastAccessChangeAt: null,
        lastAccessChangeBy: null,
        lastAccessChangeReason: null,
        createdAt: now,
        updatedAt: now,
      );
      final Student student = Student(
        id: 'stu-1',
        userId: 'stu-uid-1',
        studentNumber: 'ETU-2026-0001',
        firstName: 'Paul',
        lastName: 'Martin',
        email: 'etudiant@scolapay.fr',
        phone: null,
        program: 'Master Informatique',
        academicYear: '2026-2027',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final TuitionFee fee = TuitionFee(
        id: 'fee-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        label: 'Frais de scolarité 2026-2027',
        academicYear: '2026-2027',
        totalAmountCents: 150000,
        paidAmountCents: 50000,
        currency: 'EUR',
        dueDate: DateTime(2027, 1, 15),
        isArchived: false,
        archivedAt: null,
        archivedBy: null,
        archiveReason: null,
        reactivatedAt: null,
        reactivatedBy: null,
        reactivationReason: null,
        reactivationCount: 0,
        activeInstallmentPlanId: 'plan-1',
        createdBy: 'admin-uid-1',
        createdAt: now,
        updatedAt: now,
      );
      final InstallmentPlan plan = InstallmentPlan(
        id: 'plan-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        tuitionFeeId: 'fee-1',
        feeLabel: 'Frais de scolarité 2026-2027',
        academicYear: '2026-2027',
        currency: 'EUR',
        feeTotalAmountCents: 150000,
        initialFeePaidAmountCents: 0,
        plannedAmountCents: 150000,
        paidAmountCents: 50000,
        installmentsCount: 3,
        status: InstallmentPlanStatus.active,
        version: 1,
        notes: null,
        suspendedAt: null,
        suspendedBy: null,
        suspensionReason: null,
        closedAt: null,
        closedBy: null,
        closeReason: null,
        createdBy: 'admin-uid-1',
        updatedBy: 'admin-uid-1',
        createdAt: now,
        updatedAt: now,
      );
      final InstallmentItem inst2 = InstallmentItem(
        id: 'inst-2',
        planId: 'plan-1',
        studentId: 'stu-1',
        studentUserId: 'stu-uid-1',
        tuitionFeeId: 'fee-1',
        feeLabel: 'Frais de scolarité 2026-2027',
        planStatus: InstallmentPlanStatus.active,
        sequenceNumber: 2,
        label: 'Échéance 2 / 3',
        amountCents: 50000,
        paidAmountCents: 0,
        currency: 'EUR',
        dueDate: DateTime(2026, 12, 14),
        dueDateKey: '2026-12-14',
        status: InstallmentStatus.pending,
        paidAt: null,
        supersededAt: null,
        supersededByVersion: null,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAdminPlatformAllowedProvider.overrideWithValue(true),
            authGateStatusProvider.overrideWithValue(
              AuthGateStatus.authenticatedAdmin,
            ),
            currentUserProvider.overrideWith(
              (Ref ref) => Stream<AppUser?>.value(adminUser),
            ),
            allStudentsProvider.overrideWith(
              (Ref ref) => Stream<List<Student>>.value(<Student>[student]),
            ),
            allTuitionFeesProvider.overrideWith(
              (Ref ref) => Stream<List<TuitionFee>>.value(<TuitionFee>[fee]),
            ),
            allPaymentsProvider.overrideWith(
              (Ref ref) => Stream<List<Payment>>.value(const <Payment>[]),
            ),
            allReceiptsProvider.overrideWith(
              (Ref ref) => Stream<List<Receipt>>.value(const <Receipt>[]),
            ),
            allUsersProvider.overrideWith(
              (Ref ref) => Stream<List<AppUser>>.value(<AppUser>[adminUser]),
            ),
            allInstallmentPlansProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentPlan>>.value(<InstallmentPlan>[plan]),
            ),
            allInstallmentsProvider.overrideWith(
              (Ref ref) =>
                  Stream<List<InstallmentItem>>.value(<InstallmentItem>[inst2]),
            ),
            currentUserNotificationsProvider.overrideWith(
              (Ref ref) => Stream<List<AppNotification>>.value(
                const <AppNotification>[],
              ),
            ),
          ],
          child: const ScolaPayApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Paiements').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nouveau paiement').last);
      await tester.pumpAndSettle();

      expect(find.text('Enregistrer un paiement'), findsOneWidget);
      expect(find.text('RÉCAPITULATIF EN DIRECT'), findsOneWidget);
      expect(find.text('Toutes les filières'), findsWidgets);
      expect(find.text('Échéancier actif'), findsOneWidget);
      expect(find.text('Règlement intégral'), findsOneWidget);

      // Le bouton Valider le paiement doit être entièrement visible dans le viewport 720px sans scroll
      final Rect submitRect = tester.getRect(find.text('Valider le paiement'));
      expect(submitRect.bottom, lessThanOrEqualTo(720));

      // Interaction rapide : 50 % puis changement de mode de paiement vers Carte
      await tester.tap(find.text('50 %'));
      await tester.pumpAndSettle();
      expect(find.text('Paiement partiel'), findsOneWidget);

      await tester.tap(find.text('Carte'));
      await tester.pumpAndSettle();
      expect(find.text('Carte bancaire'), findsOneWidget);

      await tester.tap(find.text('Mensualité'));
      await tester.pumpAndSettle();
      expect(find.text('Règlement intégral'), findsOneWidget);

      // Saisie d'un montant libre supérieur à la mensualité : aucun plafond bloquant
      await tester.enterText(
        find.widgetWithText(TextFormField, '500,00'),
        '800,00',
      );
      await tester.pumpAndSettle();
      expect(find.text('Règlement + avance'), findsOneWidget);

      await tester.tap(find.text('Annuler').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({required this.profiles});

  final Map<String, AppUser> profiles;
  final StreamController<String?> _uidController =
      StreamController<String?>.broadcast();
  int signOutCalls = 0;

  void emitUid(String? uid) {
    _uidController.add(uid);
  }

  void dispose() {
    _uidController.close();
  }

  @override
  Stream<String?> watchAuthUid() => _uidController.stream;

  @override
  Stream<AppUser?> watchUserProfile(String uid) =>
      Stream<AppUser?>.value(profiles[uid]);

  @override
  Stream<List<AppUser>> watchAllUsers() =>
      Stream<List<AppUser>>.value(profiles.values.toList(growable: false));

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
    _uidController.add(null);
  }

  @override
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<void> updateFullName({
    required String uid,
    required String fullName,
  }) async {}

  @override
  Future<String> createAdminAccount({
    required String email,
    required String password,
    required String fullName,
  }) async => '';

  @override
  Future<void> manageUserAccess({
    required String targetUid,
    UserRole? role,
    bool? isActive,
    String? studentId,
    required String reason,
  }) async {}

  @override
  Future<void> syncUserAuthState({required String targetUid}) async {}
}

class _FakeNotificationRepository implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watchUserNotifications(String userId) =>
      Stream<List<AppNotification>>.value(const <AppNotification>[]);

  @override
  Future<void> markAsRead(String notificationId) async {}

  @override
  Future<void> markAllAsRead(List<AppNotification> unreadNotifications) async {}

  @override
  Future<void> sendPaymentReminder({
    required String tuitionFeeId,
    String? message,
  }) async {}

  @override
  Future<int> sendGroupPaymentReminder({
    required List<BulkNotificationRecipient> recipients,
    required String title,
    required String message,
  }) async => recipients.length;

  @override
  Future<void> registerDeviceFcmToken({
    required String uid,
    required String token,
  }) async {}

  @override
  Future<void> unregisterDeviceFcmToken({
    required String uid,
    required String token,
  }) async {}
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Coquille de navigation de l'espace Étudiant :
/// - Menu latéral repliable (`ScolaPaySideMenu`) sur grand écran (`>= 960 px`)
/// - Tiroir coulissant (`Drawer`) + barre flottante en pilule (`FloatingPillNavBar`) sur mobile/tablette.
class StudentShell extends ConsumerStatefulWidget {
  const StudentShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends ConsumerState<StudentShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _desktopSidebarOpen = true;
  Timer? _alertSyncTimer;

  @override
  void initState() {
    super.initState();
    // Synchronise automatiquement les alertes de paiement (1/3, 2/3, 3/3 et 6h)
    // sans aucune intervention de l'administration.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncPaymentAlertsSilently();
    });
    _alertSyncTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => _syncPaymentAlertsSilently(),
    );
  }

  @override
  void dispose() {
    _alertSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncPaymentAlertsSilently() async {
    if (!mounted || !AppConstants.useCloudFunctions) {
      return;
    }
    try {
      await ref
          .read(firebaseFunctionsProvider)
          .httpsCallable('syncMyPaymentAlerts')
          .call<void>();
    } catch (_) {
      // Dégradation silencieuse hors ligne ou en environnement de test unitaire.
    }
  }

  static const List<FloatingNavItem> _destinations = <FloatingNavItem>[
    FloatingNavItem(
      label: 'Accueil',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    FloatingNavItem(
      label: 'Mes frais',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    FloatingNavItem(
      label: 'Échéancier',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month_rounded,
    ),
    FloatingNavItem(
      label: 'Paiements',
      icon: Icons.payments_outlined,
      selectedIcon: Icons.payments_rounded,
    ),
    FloatingNavItem(
      label: 'Reçus',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long_rounded,
    ),
  ];

  void _onDestinationSelected(int index, {required bool closeDrawer}) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
    if (closeDrawer && (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
      Navigator.of(context).pop();
    }
  }

  static String _compactEuro(int cents) {
    if (cents % 100 == 0) {
      final int euros = cents ~/ 100;
      final String grouped = euros.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ' ',
      );
      return '$grouped €';
    }
    return CurrencyFormatter.formatCents(cents);
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = MediaQuery.sizeOf(context).width >= 960;
    final AppUser? user = ref.watch(currentUserProvider).value;
    final Student? student = ref.watch(currentStudentProfileProvider).value;
    final List<TuitionFee> fees =
        ref.watch(currentStudentTuitionFeesProvider).value ??
        const <TuitionFee>[];
    final List<Payment> payments =
        ref.watch(currentStudentPaymentsProvider).value ?? const <Payment>[];
    final List<InstallmentItem> installments =
        ref.watch(currentStudentInstallmentsProvider).value ??
        const <InstallmentItem>[];
    final int unreadNotifs = ref.watch(unreadNotificationsCountProvider);

    final TuitionBalanceSummary summary = TuitionCalculator.compute(
      fees: fees,
      payments: payments,
    );
    final DateTime now = DateTime.now();
    final bool hasOverdue = installments.any(
      (InstallmentItem i) => i.isOverdueAt(now),
    );

    final String fullName = student?.fullName ?? user?.fullName ?? 'Étudiant';
    final String subtitle =
        student?.program ?? student?.studentNumber ?? (user?.email ?? '');
    final String initials =
        student?.initials ??
        (fullName.isNotEmpty ? fullName[0].toUpperCase() : 'ET');

    Widget buildSideMenu({required bool persistent}) {
      return ScolaPaySideMenu(
        badgeLabel: 'SCOLAPAY • EUR',
        userName: fullName,
        userSubtitle: subtitle,
        userInitials: initials,
        profileActionLabel: 'Mon profil',
        onProfileAction: () {
          if (!persistent && (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
            Navigator.of(context).pop();
          }
          context.push('/student/profile');
        },
        unreadNotifications: unreadNotifs,
        isPersistent: persistent,
        itemAlertIndices: hasOverdue ? const <int>{2} : const <int>{},
        stats: <SideMenuStat>[
          SideMenuStat(
            value: _compactEuro(summary.totalAmountCents),
            label: 'Total',
          ),
          SideMenuStat(
            value: _compactEuro(summary.paidAmountCents),
            label: 'Payé',
            valueColor: AppColors.success,
          ),
          SideMenuStat(
            value: _compactEuro(summary.remainingAmountCents),
            label: 'Reste',
            valueColor: summary.remainingAmountCents > 0
                ? AppColors.primary
                : AppColors.success,
          ),
        ],
        items: _destinations,
        selectedIndex: widget.navigationShell.currentIndex,
        onDestinationSelected: (int index) =>
            _onDestinationSelected(index, closeDrawer: !persistent),
        onClose: () {
          if (persistent) {
            setState(() => _desktopSidebarOpen = false);
          } else {
            Navigator.of(context).pop();
          }
        },
        onOpenNotifications: () {
          if (!persistent && (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
            Navigator.of(context).pop();
          }
          context.push('/student/notifications');
        },
        onSignOut: () => signOutCleanly(ref),
      );
    }

    final Widget mainContent = ShellDrawerScope(
      showMenuButton: !isDesktop || !_desktopSidebarOpen,
      openMenu: () {
        if (isDesktop) {
          setState(() => _desktopSidebarOpen = true);
        } else {
          _scaffoldKey.currentState?.openDrawer();
        }
      },
      child: Scaffold(
        body: widget.navigationShell,
        bottomNavigationBar: FloatingPillNavBar(
          items: _destinations,
          selectedIndex: widget.navigationShell.currentIndex,
          onSelected: (int index) =>
              _onDestinationSelected(index, closeDrawer: false),
        ),
      ),
    );

    if (isDesktop) {
      return Scaffold(
        key: _scaffoldKey,
        body: Row(
          children: <Widget>[
            if (_desktopSidebarOpen) buildSideMenu(persistent: true),
            Expanded(child: mainContent),
          ],
        ),
      );
    }

    final double drawerWidth = (MediaQuery.sizeOf(context).width * 0.82).clamp(
      256.0,
      304.0,
    );

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        width: drawerWidth,
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: buildSideMenu(persistent: false),
      ),
      body: mainContent,
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Coquille de navigation Web Administration inspirée d'un tableau de bord scolaire moderne :
/// - Barre latérale indigo à encoche courbe active persistante et repliable (`>= 1024 px`)
/// - Bandeau supérieur blanc épuré avec année scolaire et accès notifications
/// - Barre supérieure Web compacte sur fenêtre étroite (`< 1024 px`).
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  bool _sidebarCollapsed = false;

  static const List<AdminWebNavItem> _destinations = <AdminWebNavItem>[
    AdminWebNavItem(
      label: 'Accueil',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
      section: 'Pilotage',
    ),
    AdminWebNavItem(
      label: 'Étudiants',
      icon: Icons.school_outlined,
      selectedIcon: Icons.school_rounded,
      section: 'Gestion financière',
    ),
    AdminWebNavItem(
      label: 'Paiements',
      icon: Icons.payments_outlined,
      selectedIcon: Icons.payments_rounded,
      section: 'Gestion financière',
    ),
    AdminWebNavItem(
      label: 'Échéanciers',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month_rounded,
      section: 'Gestion financière',
    ),
    AdminWebNavItem(
      label: 'Comptes',
      icon: Icons.manage_accounts_outlined,
      selectedIcon: Icons.manage_accounts_rounded,
      section: 'Administration',
    ),
  ];

  void _onDestinationSelected(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  String _initialsOf(String name) {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String s) => s.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      return 'AD';
    }
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final bool useSidebar = width >= 1024;
    final AppUser? admin = ref.watch(currentUserProvider).value;
    final List<Student> students =
        ref.watch(allStudentsProvider).value ?? const <Student>[];
    final List<TuitionFee> fees =
        ref.watch(allTuitionFeesProvider).value ?? const <TuitionFee>[];
    final List<InstallmentPlan> plans =
        ref.watch(allInstallmentPlansProvider).value ??
        const <InstallmentPlan>[];
    final List<InstallmentItem> installments =
        ref.watch(allInstallmentsProvider).value ?? const <InstallmentItem>[];
    final int unreadNotifs = ref.watch(unreadNotificationsCountProvider);

    final TuitionBalanceSummary summary = TuitionCalculator.compute(fees: fees);
    final int activeStudents = students.where((Student s) => s.isActive).length;
    final int activePlans = plans.where((InstallmentPlan p) => p.isActive).length;
    final DateTime now = DateTime.now();
    final int overdueInstallmentsCount = installments
        .where((InstallmentItem i) => !i.isSuperseded && i.isOverdueAt(now))
        .length;

    final String adminName = admin?.fullName ?? 'Administrateur';
    final String adminEmail = admin?.email ?? 'Administration ScolaPay';
    final String adminInitials = _initialsOf(adminName);

    void openNotifications() => context.push('/admin/notifications');
    void signOut() => signOutCleanly(ref);

    if (useSidebar) {
      return Scaffold(
        backgroundColor: AdminWebColors.canvasBg,
        body: Row(
          children: <Widget>[
            AdminWebSidebar(
              items: _destinations,
              selectedIndex: widget.navigationShell.currentIndex,
              onSelected: _onDestinationSelected,
              collapsed: _sidebarCollapsed,
              onToggleCollapse: () =>
                  setState(() => _sidebarCollapsed = !_sidebarCollapsed),
              adminName: adminName,
              adminEmail: adminEmail,
              adminInitials: adminInitials,
              unreadNotifications: unreadNotifs,
              overdueInstallmentsCount: overdueInstallmentsCount,
              activeStudentsCount: activeStudents,
              activePlansCount: activePlans,
              completionRate: summary.completionRate,
              onOpenNotifications: openNotifications,
              onSignOut: signOut,
            ),
            Expanded(
              child: Column(
                children: <Widget>[
                  _SchoolWelcomeTopBar(
                    adminName: adminName,
                    unreadNotifications: unreadNotifs,
                    onOpenNotifications: openNotifications,
                  ),
                  Expanded(child: widget.navigationShell),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: Column(
        children: <Widget>[
          AdminWebCompactTopBar(
            items: _destinations,
            selectedIndex: widget.navigationShell.currentIndex,
            onSelected: _onDestinationSelected,
            unreadNotifications: unreadNotifs,
            onOpenNotifications: openNotifications,
            onSignOut: signOut,
          ),
          Expanded(child: widget.navigationShell),
        ],
      ),
    );
  }
}

/// Bandeau supérieur blanc épuré inspiré du modèle (« Bienvenue… » à gauche, « Année scolaire » à droite).
class _SchoolWelcomeTopBar extends StatelessWidget {
  const _SchoolWelcomeTopBar({
    required this.adminName,
    required this.unreadNotifications,
    required this.onOpenNotifications,
  });

  final String adminName;
  final int unreadNotifications;
  final VoidCallback onOpenNotifications;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(
          bottom: BorderSide(color: AppColors.borderSubtle),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AdminWebColors.sidebarBgTop.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.irisYellow,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Bienvenue sur ScolaPay — $adminName',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.irisYellowSoft,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: AppColors.irisYellow.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.auto_stories_outlined,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Année scolaire ${AppConstants.defaultAcademicYear}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Notifications',
                onPressed: onOpenNotifications,
                icon: Badge(
                  isLabelVisible: unreadNotifications > 0,
                  label: Text('$unreadNotifications'),
                  child: const Icon(
                    Icons.notifications_none_rounded,
                    size: 21,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

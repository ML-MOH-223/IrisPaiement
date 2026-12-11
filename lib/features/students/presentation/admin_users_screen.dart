import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/students/presentation/student_dialogs.dart';

enum _UserFilter { all, admins, students, disabled }

/// Espace Administration Web : gestion contrôlée des comptes et accès (`manageUserAccess` / `syncUserAuthState`).
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  _UserFilter _filter = _UserFilter.all;
  String? _busyUid;

  static const List<AdminWebTableColumn> _tableColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Utilisateur', flex: 4),
    AdminWebTableColumn(label: 'Rôle', flex: 2),
    AdminWebTableColumn(label: 'Statut', flex: 2),
    AdminWebTableColumn(label: 'Synchro Auth', flex: 2),
    AdminWebTableColumn(
      label: 'Actions',
      flex: 3,
      alignment: Alignment.centerRight,
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleUserActive(AppUser target) async {
    final bool nextActive = !target.isActive;
    final String? reason = await showReasonDialog(
      context,
      title: nextActive ? 'Réactiver ce compte ?' : 'Désactiver ce compte ?',
      description: nextActive
          ? 'Le compte ${target.email} retrouvera immédiatement son accès ScolaPay.'
          : 'Le compte ${target.email} perdra immédiatement tout accès à Firestore, Storage et aux Cloud Functions.',
      confirmLabel: nextActive ? 'Réactiver' : 'Désactiver',
      isDestructive: !nextActive,
    );
    if (reason == null || !mounted) {
      return;
    }

    setState(() => _busyUid = target.uid);
    try {
      await ref
          .read(authRepositoryProvider)
          .manageUserAccess(
            targetUid: target.uid,
            isActive: nextActive,
            reason: reason,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nextActive
                  ? 'Compte réactivé avec succès.'
                  : 'Compte désactivé avec succès.',
            ),
          ),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyUid = null);
      }
    }
  }

  Future<void> _syncAuth(AppUser target) async {
    setState(() => _busyUid = target.uid);
    try {
      await ref
          .read(authRepositoryProvider)
          .syncUserAuthState(targetUid: target.uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Synchronisation Firebase Auth réussie.'),
          ),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyUid = null);
      }
    }
  }

  Future<void> _createAdmin() async {
    final bool created = await showCreateAdminDialog(context, ref: ref);
    if (created && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Compte administrateur créé avec succès.'),
        ),
      );
    }
  }

  Widget _buildActions(
    BuildContext context,
    AppUser user,
    bool isSelf,
    bool isBusy,
  ) {
    final ThemeData theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (user.authSyncStatus != AuthSyncStatus.synced)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: isBusy ? null : () => _syncAuth(user),
            icon: const Icon(Icons.sync_rounded, size: 16),
            label: const Text('Resynchroniser'),
          ),
        if (!isSelf)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: user.isActive
                  ? theme.colorScheme.error
                  : AppColors.success,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: isBusy ? null : () => _toggleUserActive(user),
            icon: Icon(
              user.isActive
                  ? Icons.person_off_outlined
                  : Icons.how_to_reg_outlined,
              size: 16,
            ),
            label: Text(user.isActive ? 'Désactiver' : 'Réactiver'),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 13,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    'Session active',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<AppUser>> usersAsync = ref.watch(allUsersProvider);
    final AppUser? currentAdmin = ref.watch(currentUserProvider).value;
    final ThemeData theme = Theme.of(context);

    final List<AppUser> allUsers = usersAsync.value ?? const <AppUser>[];
    final int adminsCount = allUsers.where((AppUser u) => u.isAdmin).length;
    final int studentsCount = allUsers.where((AppUser u) => !u.isAdmin).length;
    final int disabledCount = allUsers.where((AppUser u) => !u.isActive).length;

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: usersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object err, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(err).message,
          onRetry: () => ref.invalidate(allUsersProvider),
        ),
        data: (List<AppUser> users) {
          final String q = _searchController.text.trim().toLowerCase();
          final List<AppUser> filtered = users
              .where((AppUser u) {
                final bool matchesFilter = switch (_filter) {
                  _UserFilter.all => true,
                  _UserFilter.admins => u.isAdmin,
                  _UserFilter.students => !u.isAdmin,
                  _UserFilter.disabled => !u.isActive,
                };
                if (!matchesFilter) {
                  return false;
                }
                if (q.isEmpty) {
                  return true;
                }
                return u.fullName.toLowerCase().contains(q) ||
                    u.email.toLowerCase().contains(q);
              })
              .toList(growable: false);

          final Widget header = AdminWebPageHeader(
            breadcrumb: 'ADMINISTRATION • SÉCURITÉ',
            title: 'Comptes & Accès',
            countBadge: '${allUsers.length}',
            actions: <Widget>[
              ScolaPayPillButton(
                label: 'Nouvel admin',
                icon: Icons.arrow_forward_rounded,
                variant: ScolaPayPillVariant.primary,
                compact: true,
                height: 42,
                onPressed: _createAdmin,
              ),
            ],
          );

          final Widget toolbar = AdminWebToolbar(
            searchController: _searchController,
            searchHint: 'Rechercher par nom ou adresse e-mail...',
            onSearchChanged: (_) => setState(() {}),
            filters: FilterPillBar<_UserFilter>(
              selectedValue: _filter,
              onSelected: (_UserFilter value) =>
                  setState(() => _filter = value),
              options: <FilterPillOption<_UserFilter>>[
                FilterPillOption<_UserFilter>(
                  value: _UserFilter.all,
                  label: 'Tous',
                  count: allUsers.length,
                ),
                FilterPillOption<_UserFilter>(
                  value: _UserFilter.admins,
                  label: 'Admins',
                  count: adminsCount,
                ),
                FilterPillOption<_UserFilter>(
                  value: _UserFilter.students,
                  label: 'Étudiants',
                  count: studentsCount,
                ),
                FilterPillOption<_UserFilter>(
                  value: _UserFilter.disabled,
                  label: 'Désactivés',
                  count: disabledCount,
                ),
              ],
            ),
          );

          List<Widget> buildTableRows() {
            return filtered.map((AppUser user) {
              final bool isSelf = currentAdmin?.uid == user.uid;
              final bool isBusy = _busyUid == user.uid;

              return AdminWebTableRow(
                columns: _tableColumns,
                subBanner:
                    user.authSyncStatus == AuthSyncStatus.failed &&
                        user.authSyncError != null
                    ? FormErrorBanner(
                        message:
                            'Erreur synchro Auth : ${user.authSyncError}',
                      )
                    : null,
                cells: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: user.isAdmin
                              ? AppColors.primaryContainer
                              : AppColors.secondaryContainer,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          user.isAdmin
                              ? Icons.admin_panel_settings_outlined
                              : Icons.school_outlined,
                          size: 19,
                          color: user.isAdmin
                              ? AppColors.primary
                              : AppColors.secondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              isSelf
                                  ? '${user.fullName} (Vous)'
                                  : user.fullName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              user.email,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  StatusBadge(
                    label: user.role.label,
                    tone: user.isAdmin
                        ? StatusBadgeTone.info
                        : StatusBadgeTone.neutral,
                  ),
                  StatusBadge(
                    label: user.isActive ? 'Actif' : 'Désactivé',
                    tone: user.isActive
                        ? StatusBadgeTone.success
                        : StatusBadgeTone.error,
                  ),
                  StatusBadge(
                    label: user.authSyncStatus.label,
                    tone: user.authSyncStatus == AuthSyncStatus.synced
                        ? StatusBadgeTone.success
                        : StatusBadgeTone.warning,
                  ),
                  _buildActions(context, user, isSelf, isBusy),
                ],
              );
            }).toList(growable: false);
          }

          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints viewport) {
              final bool fixedDesktopFrame =
                  viewport.maxWidth >= 860 && viewport.maxHeight >= 460;

              if (fixedDesktopFrame) {
                return AdminWebContainer(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      header,
                      toolbar,
                      const SizedBox(height: 14),
                      Expanded(
                        child: filtered.isEmpty
                            ? const SurfaceCard(
                                child: EmptyStateView(
                                  icon: Icons.manage_accounts_outlined,
                                  title: 'Aucun compte trouvé',
                                  subtitle:
                                      'Essayez un autre filtre ou créez un nouveau compte.',
                                ),
                              )
                            : AdminWebTableCard(
                                columns: _tableColumns,
                                scrollableBody: true,
                                footerLabel:
                                    '${filtered.length} compte(s) affiché(s) sur ${allUsers.length}',
                                rows: buildTableRows(),
                              ),
                      ),
                    ],
                  ),
                );
              }

              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: <Widget>[
                  AdminWebContainer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        header,
                        toolbar,
                        const SizedBox(height: 14),
                        if (filtered.isEmpty)
                          const SurfaceCard(
                            padding: EdgeInsets.all(32),
                            child: EmptyStateView(
                              icon: Icons.manage_accounts_outlined,
                              title: 'Aucun compte trouvé',
                            ),
                          )
                        else
                          for (
                            int i = 0;
                            i < filtered.length;
                            i++
                          ) ...<Widget>[
                            if (i > 0) const SizedBox(height: 10),
                            _CompactUserCard(
                              user: filtered[i],
                              isSelf: currentAdmin?.uid == filtered[i].uid,
                              actions: _buildActions(
                                context,
                                filtered[i],
                                currentAdmin?.uid == filtered[i].uid,
                                _busyUid == filtered[i].uid,
                              ),
                            ),
                          ],
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _CompactUserCard extends StatelessWidget {
  const _CompactUserCard({
    required this.user,
    required this.isSelf,
    required this.actions,
  });

  final AppUser user;
  final bool isSelf;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isSelf ? '${user.fullName} (Vous)' : user.fullName,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(user.email, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              StatusBadge(
                label: user.isActive ? 'Actif' : 'Désactivé',
                tone: user.isActive
                    ? StatusBadgeTone.success
                    : StatusBadgeTone.error,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: <Widget>[
              StatusBadge(
                label: user.role.label,
                tone: user.isAdmin
                    ? StatusBadgeTone.info
                    : StatusBadgeTone.neutral,
              ),
              if (user.authSyncStatus != AuthSyncStatus.synced)
                StatusBadge(
                  label: 'Auth : ${user.authSyncStatus.label}',
                  tone: StatusBadgeTone.warning,
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: actions),
        ],
      ),
    );
  }
}

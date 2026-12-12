import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/students/presentation/student_dialogs.dart';

enum _UserCategoryTab { students, admins }

enum _AccountStatusFilter { all, active, disabled }

/// Espace Administration Web : gestion contrôlée des comptes et accès (`manageUserAccess` / `syncUserAuthState`).
/// Sépare strictement les comptes Étudiants des comptes Administrateurs.
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  _UserCategoryTab _category = _UserCategoryTab.students;
  _AccountStatusFilter _statusFilter = _AccountStatusFilter.all;
  String? _busyUid;

  static const List<AdminWebTableColumn> _tableColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Utilisateur', flex: 4),
    AdminWebTableColumn(label: 'Rôle', flex: 2),
    AdminWebTableColumn(label: 'Créé le', flex: 2),
    AdminWebTableColumn(label: 'Synchro Auth', flex: 2),
    AdminWebTableColumn(
      label: 'Situation',
      flex: 2,
      alignment: Alignment.center,
    ),
    AdminWebTableColumn(
      label: 'Actions',
      flex: 2,
      alignment: Alignment.center,
    ),
    AdminWebTableColumn(
      label: '',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
  ];

  static String _initialsOf(String name) {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String s) => s.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      return 'US';
    }
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void _openUserDetails(AppUser user, bool isSelf) {
    if (!user.isAdmin && user.studentId != null && user.studentId!.isNotEmpty) {
      context.push('/admin/students/${user.studentId}');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        final ThemeData theme = Theme.of(context);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.primary,
                child: Text(
                  _initialsOf(user.fullName),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isSelf ? '${user.fullName} (Vous)' : user.fullName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('E-mail : ${user.email}', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 6),
              Text('Rôle : ${user.role.label}', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 6),
              Text(
                'Statut : ${user.isActive ? 'Actif' : 'Désactivé'}',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Synchro Auth : ${user.authSyncStatus.label}',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Créé le : ${AppDateFormatter.formatDate(user.createdAt)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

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
    final List<AppUser> adminUsers = allUsers
        .where((AppUser u) => u.isAdmin)
        .toList(growable: false);
    final List<AppUser> studentUsers = allUsers
        .where((AppUser u) => !u.isAdmin)
        .toList(growable: false);
    final List<AppUser> scopedUsers = _category == _UserCategoryTab.admins
        ? adminUsers
        : studentUsers;
    final int scopedActiveCount = scopedUsers
        .where((AppUser u) => u.isActive)
        .length;
    final int scopedDisabledCount = scopedUsers
        .where((AppUser u) => !u.isActive)
        .length;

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
          final List<AppUser> filtered = scopedUsers
              .where((AppUser u) {
                final bool matchesStatus = switch (_statusFilter) {
                  _AccountStatusFilter.all => true,
                  _AccountStatusFilter.active => u.isActive,
                  _AccountStatusFilter.disabled => !u.isActive,
                };
                if (!matchesStatus) {
                  return false;
                }
                if (q.isEmpty) {
                  return true;
                }
                return u.fullName.toLowerCase().contains(q) ||
                    u.email.toLowerCase().contains(q);
              })
              .toList(growable: false);

          final String categoryLabel = _category == _UserCategoryTab.admins
              ? 'Administrateurs'
              : 'Comptes Étudiants';

          final Widget header = AdminWebPageHeader(
            breadcrumb: 'ADMINISTRATION • SÉCURITÉ',
            title: 'Comptes & Accès',
            countBadge: '${scopedUsers.length}',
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

          final Widget categorySwitcher = Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _CategoryTabButton(
                  icon: Icons.school_rounded,
                  label: 'Étudiants',
                  count: studentUsers.length,
                  selected: _category == _UserCategoryTab.students,
                  onTap: () => setState(() {
                    _category = _UserCategoryTab.students;
                    _statusFilter = _AccountStatusFilter.all;
                  }),
                ),
                const SizedBox(width: 4),
                _CategoryTabButton(
                  icon: Icons.admin_panel_settings_rounded,
                  label: 'Administrateurs',
                  count: adminUsers.length,
                  selected: _category == _UserCategoryTab.admins,
                  onTap: () => setState(() {
                    _category = _UserCategoryTab.admins;
                    _statusFilter = _AccountStatusFilter.all;
                  }),
                ),
              ],
            ),
          );

          final Widget toolbar = AdminWebToolbar(
            searchController: _searchController,
            searchHint: _category == _UserCategoryTab.admins
                ? 'Rechercher un administrateur...'
                : 'Rechercher un compte étudiant...',
            onSearchChanged: (_) => setState(() {}),
            trailing: categorySwitcher,
            filters: FilterPillBar<_AccountStatusFilter>(
              selectedValue: _statusFilter,
              onSelected: (_AccountStatusFilter value) =>
                  setState(() => _statusFilter = value),
              options: <FilterPillOption<_AccountStatusFilter>>[
                FilterPillOption<_AccountStatusFilter>(
                  value: _AccountStatusFilter.all,
                  label: 'Tous',
                  count: scopedUsers.length,
                ),
                FilterPillOption<_AccountStatusFilter>(
                  value: _AccountStatusFilter.active,
                  label: 'Actifs',
                  count: scopedActiveCount,
                ),
                FilterPillOption<_AccountStatusFilter>(
                  value: _AccountStatusFilter.disabled,
                  label: 'Désactivés',
                  count: scopedDisabledCount,
                ),
              ],
            ),
          );

          List<Widget> buildTableRows() {
            return filtered.map((AppUser user) {
              final bool isSelf = currentAdmin?.uid == user.uid;
              final bool isBusy = _busyUid == user.uid;
              final Color syncColor = switch (user.authSyncStatus) {
                AuthSyncStatus.synced => AppColors.textPrimary,
                AuthSyncStatus.pending => AppColors.warning,
                AuthSyncStatus.failed => AppColors.error,
              };

              return AdminWebTableRow(
                columns: _tableColumns,
                onTap: () => _openUserDetails(user, isSelf),
                subBanner:
                    user.authSyncStatus == AuthSyncStatus.failed &&
                        user.authSyncError != null
                    ? FormErrorBanner(
                        message:
                            'Erreur synchro Auth : ${user.authSyncError}',
                      )
                    : null,
                cells: <Widget>[
                  // 1. Avatar circulaire + Nom & E-mail (style Mediwave)
                  Row(
                    children: <Widget>[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: user.isAdmin
                              ? AppColors.primary
                              : const Color(0xFFE8EEF7),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _initialsOf(user.fullName),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: user.isAdmin
                                ? AppColors.irisYellow
                                : AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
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
                                fontWeight: FontWeight.w600,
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
                  // 2. Rôle en texte sobre
                  Text(
                    user.role.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // 3. Date de création
                  Text(
                    AppDateFormatter.formatDate(user.createdAt),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  // 4. Synchro Auth en gras net
                  Text(
                    user.authSyncStatus.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: syncColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // 5. Situation : anneau circulaire vert / rouge (style Mediwave)
                  Tooltip(
                    message: user.isActive ? 'Compte actif' : 'Compte désactivé',
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: user.isActive
                            ? AppColors.successContainer
                            : AppColors.errorContainer,
                        border: Border.all(
                          color: user.isActive
                              ? AppColors.success.withValues(alpha: 0.35)
                              : AppColors.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        user.isActive
                            ? Icons.verified_user_rounded
                            : Icons.block_rounded,
                        size: 16,
                        color: user.isActive
                            ? AppColors.success
                            : AppColors.error,
                      ),
                    ),
                  ),
                  // 6. Actions circulaires (✓ / ✕) style Mediwave
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      if (user.authSyncStatus != AuthSyncStatus.synced) ...<Widget>[
                        TableCircleIconButton(
                          icon: Icons.sync_rounded,
                          tooltip: 'Resynchroniser Firebase Auth',
                          color: AppColors.secondary,
                          hoverColor: AppColors.secondary,
                          onPressed: isBusy ? null : () => _syncAuth(user),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (isSelf)
                        const Tooltip(
                          message: 'Session active protégée',
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                        )
                      else ...<Widget>[
                        TableCircleIconButton(
                          icon: Icons.check_rounded,
                          tooltip: user.isActive
                              ? 'Compte déjà actif'
                              : 'Réactiver ce compte',
                          color: user.isActive
                              ? AppColors.border
                              : AppColors.success,
                          hoverColor: AppColors.success,
                          onPressed: isBusy || user.isActive
                              ? null
                              : () => _toggleUserActive(user),
                        ),
                        const SizedBox(width: 6),
                        TableCircleIconButton(
                          icon: Icons.close_rounded,
                          tooltip: user.isActive
                              ? 'Désactiver ce compte'
                              : 'Compte déjà désactivé',
                          color: user.isActive
                              ? AppColors.error
                              : AppColors.border,
                          hoverColor: AppColors.error,
                          onPressed: isBusy || !user.isActive
                              ? null
                              : () => _toggleUserActive(user),
                        ),
                      ],
                    ],
                  ),
                  // 7. Bouton pilule sombre VOIR DÉTAILS (style Mediwave)
                  TablePillActionButton(
                    label: 'Voir détails',
                    onPressed: () => _openUserDetails(user, isSelf),
                  ),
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
                                    '${filtered.length} compte(s) • $categoryLabel (${scopedUsers.length} au total)',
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

class _CategoryTabButton extends StatelessWidget {
  const _CategoryTabButton({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 15,
              color: selected ? AppColors.irisYellow : AppColors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? Colors.white : AppColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.18)
                    : Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected ? Colors.white : AppColors.textSecondary,
                  fontWeight: FontWeight.w800,
                  fontSize: 10.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

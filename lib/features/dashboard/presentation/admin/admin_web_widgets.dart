import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';

/// Palette dédiée à la console Web Administration alignée sur la charte
/// officielle de l'École IRIS (`https://ecoleiris.fr/`).
abstract final class AdminWebColors {
  static const Color sidebarBgTop = Color(0xFF001434);
  static const Color sidebarBgMid = Color(0xFF061E47);
  static const Color sidebarBgBottom = Color(0xFF000B1E);
  static const Color sidebarBorder = Color(0xFF142E5C);
  static const Color sidebarText = Color(0xFFF2F4FA);
  static const Color sidebarMuted = Color(0xFF9EB0CF);
  static const Color sidebarHover = Color(0x1AFFFFFF);
  static const Color sidebarActiveBg = Color(0x26FFFFFF);

  static const Color canvasBg = Color(0xFFF3F4F9);
  static const Color tableHeaderBg = Color(0xFFF7F8FC);
  static const Color rowHoverBg = Color(0xFFFFF9E6);

  // 4 couleurs signatures harmonisées avec ecoleiris.fr
  static const Color accentCoral = Color(0xFFC81E1E);
  static const Color accentIndigo = Color(0xFF001434);
  static const Color accentGold = Color(0xFFFDC500);
  static const Color accentEmerald = Color(0xFF26A769);
}

/// Destination de navigation de la console Web Administration.
class AdminWebNavItem {
  const AdminWebNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.section,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String section;
}

/// Conteneur centré large dédié aux vues de la console Web Administration.
class AdminWebContainer extends StatelessWidget {
  const AdminWebContainer({
    super.key,
    required this.child,
    this.maxWidth = 1360,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final bool isWide = MediaQuery.sizeOf(context).width >= 860;
    final EdgeInsetsGeometry effectivePadding =
        padding ?? EdgeInsets.symmetric(horizontal: isWide ? 28 : 16);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: effectivePadding, child: child),
      ),
    );
  }
}

/// En-tête de page structuré sur bandeau blanc net (fil d'Ariane, titre, actions à droite).
class AdminWebPageHeader extends StatelessWidget {
  const AdminWebPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.breadcrumb,
    this.countBadge,
    this.actions = const <Widget>[],
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final String? breadcrumb;
  final String? countBadge;
  final List<Widget> actions;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isWide = MediaQuery.sizeOf(context).width >= 760;

    return Padding(
      padding: EdgeInsets.fromLTRB(0, isWide ? 12 : 10, 0, isWide ? 12 : 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (onBack != null) ...<Widget>[
                  Material(
                    color: AppColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                      side: const BorderSide(color: AppColors.borderCard),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onBack,
                      child: const SizedBox(
                        width: 38,
                        height: 38,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 19,
                          color: AdminWebColors.accentIndigo,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (breadcrumb != null) ...<Widget>[
                        Text(
                          breadcrumb!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AdminWebColors.accentIndigo,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                      ],
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 6,
                        children: <Widget>[
                          Text(
                            title,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontSize: isWide ? 21 : 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (countBadge != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AdminWebColors.accentIndigo.withValues(
                                  alpha: 0.11,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Text(
                                countBadge!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AdminWebColors.accentIndigo,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
        ],
      ),
    );
  }
}

/// Carte KPI signature à bande verticale colorée à gauche, icône expressive,
/// séparateur vertical fin et chiffres tabulaires mis en valeur au centre/droite.
class AdminWebStatCard extends StatefulWidget {
  const AdminWebStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
    this.caption,
    this.badge,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accentColor;
  final String? caption;
  final Widget? badge;
  final VoidCallback? onTap;

  @override
  State<AdminWebStatCard> createState() => _AdminWebStatCardState();
}

class _AdminWebStatCardState extends State<AdminWebStatCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool interactive = widget.onTap != null;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0,
          _hovered ? (interactive ? -3.0 : -1.5) : 0.0,
          0,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _hovered
                ? widget.accentColor.withValues(alpha: 0.45)
                : AppColors.borderCard,
            width: 1.1,
          ),
          boxShadow: _hovered ? AppShadows.cardHover : AppShadows.cardSoft,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: widget.accentColor.withValues(alpha: 0.03),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Bande verticale colorée signature à gauche (5,5 px)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: _hovered ? 7 : 5.5,
                    color: widget.accentColor,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        children: <Widget>[
                          // Zone icône expressive à gauche
                          AnimatedScale(
                            scale: _hovered ? 1.08 : 1.0,
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color:
                                    widget.accentColor.computeLuminance() > 0.45
                                    ? (_hovered
                                          ? AppColors.irisYellow.withValues(
                                              alpha: 0.32,
                                            )
                                          : AppColors.irisYellowSoft)
                                    : widget.accentColor.withValues(
                                        alpha: _hovered ? 0.16 : 0.11,
                                      ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                widget.icon,
                                size: 22,
                                color:
                                    widget.accentColor.computeLuminance() > 0.45
                                    ? AppColors.irisYellowDark
                                    : widget.accentColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Trait séparateur vertical fin (signature du modèle)
                          Container(
                            width: 1,
                            height: 36,
                            color: AppColors.borderSubtle,
                          ),
                          const SizedBox(width: 12),
                          // Libellé + valeur principale + sous-info
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Text(
                                  widget.label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    widget.value,
                                    style: AppTextStyles.amountLarge(
                                      context,
                                      color: AppColors.textPrimary,
                                    ).copyWith(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                                if (widget.badge != null ||
                                    widget.caption != null) ...<Widget>[
                                  const SizedBox(height: 3),
                                  Row(
                                    children: <Widget>[
                                      if (widget.badge != null) ...<Widget>[
                                        Flexible(child: widget.badge!),
                                        if (widget.caption != null)
                                          const SizedBox(width: 6),
                                      ],
                                      if (widget.caption != null)
                                        Expanded(
                                          child: Text(
                                            widget.caption!,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: AppColors.textMuted,
                                                  fontSize: 11,
                                                ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte de section SaaS blanche arrondie avec ombre visible et en-tête épuré.
class AdminWebSectionCard extends StatelessWidget {
  const AdminWebSectionCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.icon,
    this.count,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
    this.showHeaderDivider = false,
    this.expandChild = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final int? count;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool showHeaderDivider;
  final bool expandChild;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Widget body = Padding(padding: padding, child: child);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderCard, width: 1.1),
        boxShadow: AppShadows.cardSoft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 13, 14, 10),
            child: Row(
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AdminWebColors.accentIndigo.withValues(
                        alpha: 0.09,
                      ),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      icon,
                      size: 16,
                      color: AdminWebColors.accentIndigo,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (count != null) ...<Widget>[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AdminWebColors.canvasBg,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Text(
                                '$count',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AdminWebColors.accentIndigo,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...<Widget>[
                  const SizedBox(width: 10),
                  trailing!,
                ],
              ],
            ),
          ),
          if (showHeaderDivider) const Divider(height: 1),
          if (expandChild) Expanded(child: body) else body,
        ],
      ),
    );
  }
}

/// Barre d'outils horizontale Web regroupant recherche et filtres dans une carte épurée.
class AdminWebToolbar extends StatelessWidget {
  const AdminWebToolbar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    this.filters,
    this.trailing,
  });

  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final Widget? filters;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bool isWide = MediaQuery.sizeOf(context).width >= 920;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderCard, width: 1.1),
        boxShadow: AppShadows.cardSoft,
      ),
      child: isWide
          ? Row(
              children: <Widget>[
                SizedBox(
                  width: 340,
                  child: ModernSearchBar(
                    controller: searchController,
                    hintText: searchHint,
                    onChanged: onSearchChanged,
                  ),
                ),
                if (filters != null) ...<Widget>[
                  const SizedBox(width: 14),
                  Expanded(child: filters!),
                ] else
                  const Spacer(),
                if (trailing != null) ...<Widget>[
                  const SizedBox(width: 12),
                  trailing!,
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ModernSearchBar(
                  controller: searchController,
                  hintText: searchHint,
                  onChanged: onSearchChanged,
                ),
                if (filters != null) ...<Widget>[
                  const SizedBox(height: 10),
                  filters!,
                ],
                if (trailing != null) ...<Widget>[
                  const SizedBox(height: 10),
                  trailing!,
                ],
              ],
            ),
    );
  }
}

/// Définition d'une colonne de tableau Web SaaS.
class AdminWebTableColumn {
  const AdminWebTableColumn({
    required this.label,
    this.flex = 1,
    this.alignment = Alignment.centerLeft,
  });

  final String label;
  final int flex;
  final Alignment alignment;
}

/// Tableau de données Web moderne inspiré du template SaaS épuré :
/// - Conteneur blanc flottant à ombre douce,
/// - En-tête blanc minimaliste avec séparateur fin,
/// - Lignes aérées à survol doux,
/// - Pied de page avec compteur et pagination interactive (< 1 2 3 ... >).
class AdminWebTableCard extends StatefulWidget {
  const AdminWebTableCard({
    super.key,
    required this.columns,
    required this.rows,
    this.footerLabel,
    this.scrollableBody = false,
    this.enablePagination = true,
    this.pageSize = 7,
  });

  final List<AdminWebTableColumn> columns;
  final List<Widget> rows;
  final String? footerLabel;
  final bool scrollableBody;
  final bool enablePagination;
  final int pageSize;

  @override
  State<AdminWebTableCard> createState() => _AdminWebTableCardState();
}

class _AdminWebTableCardState extends State<AdminWebTableCard> {
  int _currentPage = 1;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int totalRows = widget.rows.length;
    final int safePageSize = widget.pageSize < 1 ? 7 : widget.pageSize;
    final int totalPages = widget.enablePagination && totalRows > 0
        ? (totalRows + safePageSize - 1) ~/ safePageSize
        : 1;
    final int effectivePage = _currentPage.clamp(1, totalPages);
    final int startIdx = widget.enablePagination
        ? (effectivePage - 1) * safePageSize
        : 0;
    final int endIdx = widget.enablePagination
        ? (startIdx + safePageSize).clamp(0, totalRows)
        : totalRows;
    final List<Widget> visibleRows = totalRows == 0
        ? const <Widget>[]
        : widget.rows.sublist(startIdx, endIdx);

    final String summaryText = totalRows == 0
        ? (widget.footerLabel ?? 'Aucun enregistrement')
        : widget.enablePagination
        ? 'Affichage de ${startIdx + 1}–$endIdx sur $totalRows enregistrements'
        : (widget.footerLabel ?? '$totalRows enregistrement(s)');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEAEEF5)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0D001434),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // En-tête minimaliste blanc (style template SaaS)
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
            child: Row(
              children: <Widget>[
                for (int i = 0; i < widget.columns.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 14),
                  Expanded(
                    flex: widget.columns[i].flex,
                    child: Align(
                      alignment: widget.columns[i].alignment,
                      child: Text(
                        widget.columns[i].label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                          color: const Color(0xFF7B8798),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFEDF1F7)),
          if (widget.scrollableBody)
            Expanded(
              child: ListView.separated(
                itemCount: visibleRows.length,
                separatorBuilder: (_, _) => const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF2F5FA),
                ),
                itemBuilder: (_, int i) => visibleRows[i],
              ),
            )
          else
            for (int i = 0; i < visibleRows.length; i++) ...<Widget>[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF2F5FA),
                ),
              visibleRows[i],
            ],
          if (widget.enablePagination || widget.footerLabel != null) ...<Widget>[
            const Divider(height: 1, thickness: 1, color: Color(0xFFF0F3F8)),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      summaryText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF8C97A8),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.enablePagination && totalRows > 0)
                    _TablePaginationBar(
                      currentPage: effectivePage,
                      totalPages: totalPages,
                      onPageChanged: (int page) =>
                          setState(() => _currentPage = page),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TablePaginationBar extends StatelessWidget {
  const _TablePaginationBar({
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
  });

  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  List<int?> _buildPageItems() {
    if (totalPages <= 7) {
      return List<int?>.generate(totalPages, (int i) => i + 1);
    }
    final List<int?> items = <int?>[1];
    final int start = (currentPage - 1).clamp(2, totalPages - 3);
    final int end = (currentPage + 1).clamp(4, totalPages - 1);
    if (start > 2) {
      items.add(null);
    }
    for (int p = start; p <= end; p++) {
      items.add(p);
    }
    if (end < totalPages - 1) {
      items.add(null);
    }
    items.add(totalPages);
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final List<int?> pageItems = _buildPageItems();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _PaginationArrowButton(
          icon: Icons.chevron_left_rounded,
          enabled: currentPage > 1,
          onTap: () => onPageChanged(currentPage - 1),
        ),
        const SizedBox(width: 6),
        for (final int? item in pageItems)
          if (item == null)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '···',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF9AA5B6),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: item == currentPage ? null : () => onPageChanged(item),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: item == currentPage
                        ? AppColors.primary
                        : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$item',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: item == currentPage
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: item == currentPage
                          ? Colors.white
                          : const Color(0xFF7B8798),
                    ),
                  ),
                ),
              ),
            ),
        const SizedBox(width: 6),
        _PaginationArrowButton(
          icon: Icons.chevron_right_rounded,
          enabled: currentPage < totalPages,
          onTap: () => onPageChanged(currentPage + 1),
        ),
      ],
    );
  }
}

class _PaginationArrowButton extends StatelessWidget {
  const _PaginationArrowButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: enabled ? onTap : null,
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled ? const Color(0xFFDCE3EE) : const Color(0xFFEDF1F7),
          ),
        ),
        child: Icon(
          icon,
          size: 17,
          color: enabled ? AppColors.primary : const Color(0xFFCBD4E1),
        ),
      ),
    );
  }
}

/// Bouton pillule bleu nuit IRIS pour l'action principale d'une ligne de tableau
/// (inspiré du bouton « VIEW DETAILS » du template).
class TablePillActionButton extends StatefulWidget {
  const TablePillActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.backgroundColor = AppColors.primary,
    this.hoverColor = const Color(0xFF0A2756),
  });

  final String label;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color hoverColor;

  @override
  State<TablePillActionButton> createState() => _TablePillActionButtonState();
}

class _TablePillActionButtonState extends State<TablePillActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: !enabled
                ? const Color(0xFFE2E8F0)
                : (_hovered ? widget.hoverColor : widget.backgroundColor),
            borderRadius: BorderRadius.circular(999),
            boxShadow: enabled && _hovered
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x24001434),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Text(
            widget.label.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.55,
              color: enabled ? Colors.white : const Color(0xFF94A3B8),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// Bouton d'action circulaire épuré à bordure fine pour les actions secondaires de ligne
/// (inspiré des cercles (✓) / (✕) du template).
class TableCircleIconButton extends StatefulWidget {
  const TableCircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color = const Color(0xFF64748B),
    this.hoverColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color color;
  final Color? hoverColor;

  @override
  State<TableCircleIconButton> createState() => _TableCircleIconButtonState();
}

class _TableCircleIconButtonState extends State<TableCircleIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null;
    final Color accent = widget.hoverColor ?? widget.color;

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered && enabled
                  ? accent.withValues(alpha: 0.1)
                  : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: _hovered && enabled
                    ? accent.withValues(alpha: 0.55)
                    : const Color(0xFFDCE3EE),
                width: 1.15,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 15,
              color: enabled
                  ? (_hovered ? accent : widget.color)
                  : const Color(0xFFCBD5E1),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ligne de tableau Web aérée avec survol doux, filet gauche discret et clic optionnel.
class AdminWebTableRow extends StatefulWidget {
  const AdminWebTableRow({
    super.key,
    required this.columns,
    required this.cells,
    this.onTap,
    this.subBanner,
  }) : assert(columns.length == cells.length);

  final List<AdminWebTableColumn> columns;
  final List<Widget> cells;
  final VoidCallback? onTap;
  final Widget? subBanner;

  @override
  State<AdminWebTableRow> createState() => _AdminWebTableRowState();
}

class _AdminWebTableRowState extends State<AdminWebTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Widget rowContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              for (int i = 0; i < widget.columns.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 14),
                Expanded(
                  flex: widget.columns[i].flex,
                  child: Align(
                    alignment: widget.columns[i].alignment,
                    child: widget.cells[i],
                  ),
                ),
              ],
            ],
          ),
          if (widget.subBanner != null) ...<Widget>[
            const SizedBox(height: 10),
            widget.subBanner!,
          ],
        ],
      ),
    );

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFFF8FAFE) : Colors.white,
          border: Border(
            left: BorderSide(
              color: _hovered ? AppColors.primary : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: widget.onTap != null
            ? InkWell(onTap: widget.onTap, child: rowContent)
            : rowContent,
      ),
    );
  }
}

/// Barre latérale scolaire indigo/bleu nuit avec encoche active courbe inversée
/// se fondant dans le fond de page (signature exacte du modèle).
class AdminWebSidebar extends StatelessWidget {
  const AdminWebSidebar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.adminName,
    required this.adminEmail,
    required this.adminInitials,
    required this.unreadNotifications,
    required this.overdueInstallmentsCount,
    required this.activeStudentsCount,
    required this.activePlansCount,
    required this.completionRate,
    required this.onOpenNotifications,
    required this.onSignOut,
  });

  final List<AdminWebNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final String adminName;
  final String adminEmail;
  final String adminInitials;
  final int unreadNotifications;
  final int overdueInstallmentsCount;
  final int activeStudentsCount;
  final int activePlansCount;
  final double completionRate;
  final VoidCallback onOpenNotifications;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double width = collapsed ? 82 : 244;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: width,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AdminWebColors.sidebarBgTop,
            AdminWebColors.sidebarBgMid,
            AdminWebColors.sidebarBgBottom,
          ],
        ),
      ),
      child: Stack(
        children: <Widget>[
          // Illustration géométrique subtile en pied de barre latérale (écho visuel doux)
          Positioned(
            bottom: -48,
            left: -36,
            child: IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      const Color(0xFF6376D6).withValues(alpha: 0.24),
                      const Color(0xFF6376D6).withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool isCompact = collapsed || constraints.maxWidth < 205;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // 1. Marque centrée ScolaPay + bouton replier
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 12 : 18,
                        22,
                        isCompact ? 12 : 14,
                        18,
                      ),
                      child: Row(
                        mainAxisAlignment: isCompact
                            ? MainAxisAlignment.center
                            : MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          if (!isCompact)
                            Expanded(
                              child: Row(
                                children: <Widget>[
                                  const IrisLogo.badge(size: 40, radius: 11),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          'ScolaPay',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 17,
                                                letterSpacing: -0.3,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'École IRIS • EUR',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: AppColors.irisYellow,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            const IrisLogo.badge(size: 38, radius: 11),
                          if (!isCompact)
                            Tooltip(
                              message: 'Réduire le menu',
                              child: InkWell(
                                onTap: onToggleCollapse,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.chevron_left_rounded,
                                    size: 18,
                                    color: AdminWebColors.sidebarMuted,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    if (isCompact)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Center(
                          child: Tooltip(
                            message: 'Déployer le menu',
                            child: InkWell(
                              onTap: onToggleCollapse,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 34,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AdminWebColors.sidebarMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 2. Liste de navigation avec onglet actif à encoche courbe inversée
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: <Widget>[
                          for (int i = 0; i < items.length; i++)
                            _CurvedSidebarTabTile(
                              item: items[i],
                              selected: i == selectedIndex,
                              collapsed: isCompact,
                              badgeCount: i == 3 ? overdueInstallmentsCount : 0,
                              badgeColor: AdminWebColors.accentCoral,
                              onTap: () => onSelected(i),
                            ),
                          _CurvedSidebarTabTile(
                            item: const AdminWebNavItem(
                              label: 'Notifications',
                              icon: Icons.notifications_none_rounded,
                              selectedIcon: Icons.notifications_rounded,
                              section: 'Administration',
                            ),
                            selected: false,
                            collapsed: isCompact,
                            badgeCount: unreadNotifications,
                            badgeColor: AdminWebColors.accentEmerald,
                            onTap: onOpenNotifications,
                          ),
                        ],
                      ),
                    ),

                    // 3. Carte synthétique recouvrement dans le bas de la barre
                    if (!isCompact)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      'Recouvrement',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: AdminWebColors.sidebarMuted,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${(completionRate * 100).round()} %',
                                    style: AppTextStyles.amountSmall(
                                      context,
                                      color: AppColors.irisYellow,
                                    ).copyWith(fontSize: 12.5),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TuitionProgressBar(
                                progress: completionRate,
                                height: 5,
                                onDark: true,
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      '$activeStudentsCount inscrit(s)',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '$activePlansCount plan(s)',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AdminWebColors.sidebarMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                    Container(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.1),
                    ),

                    // 4. Profil administrateur + Déconnexion
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 10 : 14,
                        vertical: 12,
                      ),
                      child: isCompact
                          ? Column(
                              children: <Widget>[
                                Tooltip(
                                  message: '$adminName ($adminEmail)',
                                  child: CircleAvatar(
                                    radius: 18,
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.18,
                                    ),
                                    child: Text(
                                      adminInitials,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                IconButton(
                                  tooltip: 'Se déconnecter',
                                  onPressed: onSignOut,
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 19,
                                    color: AdminWebColors.sidebarMuted,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: <Widget>[
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.18,
                                  ),
                                  child: Text(
                                    adminInitials,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        adminName,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        adminEmail,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color:
                                                  AdminWebColors.sidebarMuted,
                                              fontSize: 10.5,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Se déconnecter',
                                  onPressed: onSignOut,
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 18,
                                    color: AdminWebColors.sidebarMuted,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Tuile de navigation avec découpe active courbe inversée se fondant dans le fond clair à droite.
class _CurvedSidebarTabTile extends StatefulWidget {
  const _CurvedSidebarTabTile({
    required this.item,
    required this.selected,
    required this.collapsed,
    required this.badgeCount,
    required this.badgeColor,
    required this.onTap,
  });

  final AdminWebNavItem item;
  final bool selected;
  final bool collapsed;
  final int badgeCount;
  final Color badgeColor;
  final VoidCallback onTap;

  @override
  State<_CurvedSidebarTabTile> createState() => _CurvedSidebarTabTileState();
}

class _CurvedSidebarTabTileState extends State<_CurvedSidebarTabTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color fgColor = widget.selected
        ? AdminWebColors.sidebarBgTop
        : Colors.white.withValues(alpha: _hovered ? 1.0 : 0.85);

    final Widget innerRow = SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: widget.collapsed
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: <Widget>[
          if (!widget.collapsed) const SizedBox(width: 18),
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Icon(
                widget.selected ? widget.item.selectedIcon : widget.item.icon,
                size: 20,
                color: widget.selected
                    ? AdminWebColors.accentIndigo
                    : (_hovered ? Colors.white : AdminWebColors.sidebarMuted),
              ),
              if (widget.collapsed && widget.badgeCount > 0)
                Positioned(
                  right: -3,
                  top: -3,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: widget.badgeColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          if (!widget.collapsed) ...<Widget>[
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                widget.item.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: fgColor,
                  fontWeight: widget.selected
                      ? FontWeight.w800
                      : FontWeight.w500,
                  fontSize: 13.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.badgeCount > 0) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: widget.badgeColor,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  widget.badgeCount > 99 ? '99+' : '${widget.badgeCount}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 14),
          ],
        ],
      ),
    );

    final Widget tile = Padding(
      padding: EdgeInsets.only(
        left: widget.collapsed ? 10 : 14,
        top: 2,
        bottom: 2,
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: CustomPaint(
          painter: widget.selected
              ? const _CurvedActiveTabPainter(color: AdminWebColors.canvasBg)
              : null,
          child: Material(
            color: widget.selected
                ? Colors.transparent
                : (_hovered ? AdminWebColors.sidebarHover : Colors.transparent),
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(24),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: innerRow,
            ),
          ),
        ),
      ),
    );

    if (widget.collapsed) {
      return Tooltip(message: widget.item.label, child: tile);
    }
    return tile;
  }
}

/// Peint la pilule active avec ses deux courbes concaves supérieure et inférieure
/// reliant de façon fluide l'onglet actif au fond de page à droite.
class _CurvedActiveTabPainter extends CustomPainter {
  const _CurvedActiveTabPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()..color = color;
    const double r = 24;
    const double scoop = 14;
    final double w = size.width;
    final double h = size.height;

    final Path path = Path()
      ..moveTo(r, 0)
      ..lineTo(w - scoop, 0)
      ..quadraticBezierTo(w, 0, w, -scoop)
      ..lineTo(w, h + scoop)
      ..quadraticBezierTo(w, h, w - scoop, h)
      ..lineTo(r, h)
      ..arcToPoint(
        const Offset(r, 0),
        radius: const Radius.circular(r),
        clockwise: true,
      )
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CurvedActiveTabPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Barre supérieure Web compacte utilisée lorsque la fenêtre navigateur est étroite (`< 1024 px`).
class AdminWebCompactTopBar extends StatelessWidget {
  const AdminWebCompactTopBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.unreadNotifications,
    required this.onOpenNotifications,
    required this.onSignOut,
  });

  final List<AdminWebNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final int unreadNotifications;
  final VoidCallback onOpenNotifications;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      decoration: const BoxDecoration(
        color: AdminWebColors.sidebarBgTop,
        border: Border(
          bottom: BorderSide(color: AdminWebColors.sidebarBorder),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: <Widget>[
              const IrisLogo.badge(size: 34, radius: 9),
              const SizedBox(width: 10),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (int i = 0; i < items.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 4),
                        Material(
                          color: i == selectedIndex
                              ? AdminWebColors.canvasBg
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => onSelected(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    i == selectedIndex
                                        ? items[i].selectedIcon
                                        : items[i].icon,
                                    size: 16,
                                    color: i == selectedIndex
                                        ? AdminWebColors.accentIndigo
                                        : AdminWebColors.sidebarMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    items[i].label,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: i == selectedIndex
                                          ? AdminWebColors.sidebarBgTop
                                          : AdminWebColors.sidebarText,
                                      fontWeight: i == selectedIndex
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Notifications',
                onPressed: onOpenNotifications,
                icon: Badge(
                  isLabelVisible: unreadNotifications > 0,
                  label: Text('$unreadNotifications'),
                  child: const Icon(
                    Icons.notifications_none_rounded,
                    color: AdminWebColors.sidebarText,
                    size: 20,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Se déconnecter',
                onPressed: onSignOut,
                icon: const Icon(
                  Icons.logout_rounded,
                  color: AdminWebColors.sidebarMuted,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

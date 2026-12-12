import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/utils/validators.dart';

/// Animation légère d'apparition (fondu + glissement vertical doux de 10 px).
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
    this.offsetY = 10,
  });

  final Widget child;
  final Duration duration;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double t, Widget? animatedChild) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, offsetY * (1 - t)),
            child: animatedChild,
          ),
        );
      },
      child: child,
    );
  }
}

enum StatusBadgeTone { success, warning, error, info, neutral }

/// Indicateur synthétique affiché dans la carte 3 colonnes du menu latéral.
class SideMenuStat {
  const SideMenuStat({
    required this.value,
    required this.label,
    this.valueColor,
  });

  final String value;
  final String label;
  final Color? valueColor;
}

/// Portée héritée permettant aux écrans racines d'ouvrir le menu latéral ou le tiroir.
class ShellDrawerScope extends InheritedWidget {
  const ShellDrawerScope({
    super.key,
    required this.openMenu,
    required this.showMenuButton,
    required super.child,
  });

  final VoidCallback openMenu;
  final bool showMenuButton;

  static ShellDrawerScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ShellDrawerScope>();
  }

  /// Retourne un bouton d'ouverture de menu si le tiroir/menu est replié, sinon `null`.
  static Widget? appBarLeading(BuildContext context) {
    final ShellDrawerScope? scope = maybeOf(context);
    if (scope == null || !scope.showMenuButton) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Center(
        child: Material(
          color: AppColors.surface,
          shape: const CircleBorder(
            side: BorderSide(color: AppColors.borderSubtle),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: scope.openMenu,
            child: const SizedBox(
              width: 38,
              height: 38,
              child: Icon(
                Icons.menu_rounded,
                size: 20,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool updateShouldNotify(ShellDrawerScope oldWidget) {
    return showMenuButton != oldWidget.showMenuButton;
  }
}

/// Menu latéral / tiroir moderne blanc avec en-tête profil, 3 KPI, barre verticale active et pied de page.
class ScolaPaySideMenu extends StatelessWidget {
  const ScolaPaySideMenu({
    super.key,
    required this.badgeLabel,
    required this.userName,
    required this.userSubtitle,
    required this.userInitials,
    required this.stats,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onClose,
    required this.onOpenNotifications,
    required this.onSignOut,
    this.unreadNotifications = 0,
    this.profileActionLabel,
    this.onProfileAction,
    this.itemAlertIndices = const <int>{},
    this.isPersistent = false,
  });

  final String badgeLabel;
  final String userName;
  final String userSubtitle;
  final String userInitials;
  final List<SideMenuStat> stats;
  final List<FloatingNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onClose;
  final VoidCallback onOpenNotifications;
  final VoidCallback onSignOut;
  final int unreadNotifications;
  final String? profileActionLabel;
  final VoidCallback? onProfileAction;
  final Set<int> itemAlertIndices;
  final bool isPersistent;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      width: 296,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.horizontal(
          right: Radius.circular(28),
        ),
        border: isPersistent
            ? const Border(
                right: BorderSide(color: AppColors.borderSubtle),
              )
            : null,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 28,
            offset: const Offset(6, 0),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 1. Barre utilitaire supérieure : Fermer / Pilule sombre / Notifications
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Row(
                children: <Widget>[
                  _CircularMenuActionButton(
                    icon: Icons.close_rounded,
                    tooltip: isPersistent ? 'Replier le menu' : 'Fermer',
                    onTap: onClose,
                  ),
                  const Spacer(),
                  _CircularMenuActionButton(
                    icon: Icons.notifications_none_rounded,
                    tooltip: 'Notifications',
                    showDot: unreadNotifications > 0,
                    onTap: onOpenNotifications,
                  ),
                ],
              ),
            ),

            // 2. En-tête profil utilisateur
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: AppGradients.brandMark,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      userInitials,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          userName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          userSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (profileActionLabel != null &&
                            onProfileAction != null) ...<Widget>[
                          const SizedBox(height: 3),
                          GestureDetector(
                            onTap: onProfileAction,
                            child: Text(
                              profileActionLabel!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 3. Carte synthétique 3 colonnes (inspirée du modèle)
            if (stats.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryContainer.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.secondary.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      for (int i = 0; i < stats.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(
                            width: 1,
                            height: 26,
                            color: AppColors.borderSubtle,
                          ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    stats[i].value,
                                    style: AppTextStyles.amountSmall(
                                      context,
                                      color:
                                          stats[i].valueColor ??
                                          AppColors.textPrimary,
                                    ).copyWith(fontSize: 13.5),
                                    maxLines: 1,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  stats[i].label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

            const Divider(height: 1),

            // 4. Liste de navigation avec barre verticale active sur le bord gauche
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 10),
                children: <Widget>[
                  for (int i = 0; i < items.length; i++)
                    _SideMenuNavTile(
                      item: items[i],
                      selected: i == selectedIndex,
                      showAlertDots: itemAlertIndices.contains(i),
                      onTap: () => onDestinationSelected(i),
                    ),
                  _SideMenuNavTile(
                    item: const FloatingNavItem(
                      label: 'Notifications',
                      icon: Icons.notifications_none_rounded,
                      selectedIcon: Icons.notifications_rounded,
                    ),
                    selected: false,
                    badgeCount: unreadNotifications,
                    onTap: onOpenNotifications,
                  ),
                ],
              ),
            ),

            // 5. Pied de page : Déconnexion + version discrète
            const Divider(height: 1),
            InkWell(
              onTap: onSignOut,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.logout_rounded,
                      size: 21,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 16),
                    Text(
                      'Déconnexion',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 14, top: 2),
              child: Text(
                'ScolaPay v1.0.0',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted.withValues(alpha: 0.65),
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircularMenuActionButton extends StatelessWidget {
  const _CircularMenuActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.showDot = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Icon(icon, size: 18, color: AppColors.textPrimary),
                if (showDot)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SideMenuNavTile extends StatelessWidget {
  const _SideMenuNavTile({
    required this.item,
    required this.selected,
    required this.onTap,
    this.showAlertDots = false,
    this.badgeCount = 0,
  });

  final FloatingNavItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool showAlertDots;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Material(
      color: selected
          ? AppColors.secondaryContainer.withValues(alpha: 0.42)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppColors.surfaceSubtle.withValues(alpha: 0.65),
        child: SizedBox(
          height: 52,
          child: Row(
            children: <Widget>[
              // Barre verticale d'état actif sur le bord gauche (signature du modèle)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: 3.5,
                height: selected ? 28 : 0,
                decoration: const BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Icon(
                selected ? item.selectedIcon : item.icon,
                size: 21,
                color: selected
                    ? AppColors.secondary
                    : AppColors.primaryLight.withValues(alpha: 0.85),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  item.label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 14.5,
                    color: selected
                        ? AppColors.primary
                        : AppColors.textPrimary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badgeCount > 0)
                Container(
                  margin: const EdgeInsets.only(right: 18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryContainer,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                )
              else if (showAlertDots)
                Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: AppColors.warning,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Destination d'une barre de navigation flottante en pilule.
class FloatingNavItem {
  const FloatingNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Barre de navigation moderne flottante en capsule blanche avec pilule active bleu marine.
class FloatingPillNavBar extends StatelessWidget {
  const FloatingPillNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<FloatingNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const double _barHeight = 68;
  static const double _topOverflow = 22;
  static const double _circleSize = 52;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    final ThemeData theme = Theme.of(context);
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final bool isVeryNarrow = screenWidth < 360;
    final bool isCompact = screenWidth < 430;
    final int safeIndex = selectedIndex.clamp(0, items.length - 1);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isVeryNarrow ? 8 : (isCompact ? 12 : 20),
          0,
          isVeryNarrow ? 8 : (isCompact ? 12 : 20),
          12,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double barWidth = constraints.maxWidth;
                final double itemWidth = barWidth / items.length;
                final double targetCenterX =
                    (safeIndex + 0.5) * itemWidth;

                return SizedBox(
                  height: _barHeight + _topOverflow,
                  width: barWidth,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: targetCenterX),
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    builder: (BuildContext context, double notchX, _) {
                      return Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          // Barre blanche arrondie avec encoche courbe animée
                          Positioned(
                            left: 0,
                            right: 0,
                            top: _topOverflow,
                            height: _barHeight,
                            child: CustomPaint(
                              painter: _CurvedNotchedBarPainter(
                                notchCenterX: notchX,
                                notchWidth: (itemWidth * 0.92).clamp(64.0, 84.0),
                                notchDepth: 28,
                                cornerRadius: 22,
                              ),
                            ),
                          ),

                          // Cercle actif flottant dans le berceau courbé
                          Positioned(
                            left: notchX - (_circleSize / 2),
                            top: 2,
                            child: IgnorePointer(
                              child: Container(
                                width: _circleSize,
                                height: _circleSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.surface,
                                  border: Border.all(
                                    color: AppColors.secondary.withValues(
                                      alpha: 0.28,
                                    ),
                                    width: 1.5,
                                  ),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.16,
                                      ),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.secondaryContainer,
                                      border: Border.all(
                                        color: AppColors.secondary,
                                        width: 1.8,
                                      ),
                                    ),
                                    child: Icon(
                                      items[safeIndex].selectedIcon,
                                      size: 21,
                                      color: AppColors.secondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Zones cliquables & libellés alignés
                          Positioned(
                            left: 0,
                            right: 0,
                            top: _topOverflow,
                            height: _barHeight,
                            child: Row(
                              children: <Widget>[
                                for (int i = 0; i < items.length; i++)
                                  Expanded(
                                    child: _NotchedNavItemButton(
                                      item: items[i],
                                      selected: i == safeIndex,
                                      compact: isVeryNarrow,
                                      textTheme: theme.textTheme,
                                      onTap: () => onSelected(i),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NotchedNavItemButton extends StatelessWidget {
  const _NotchedNavItemButton({
    required this.item,
    required this.selected,
    required this.compact,
    required this.textTheme,
    required this.onTap,
  });

  final FloatingNavItem item;
  final bool selected;
  final bool compact;
  final TextTheme textTheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
        child: Column(
          mainAxisAlignment: selected
              ? MainAxisAlignment.end
              : MainAxisAlignment.center,
          children: <Widget>[
            if (!selected) ...<Widget>[
              Icon(
                item.icon,
                size: compact ? 20 : 22,
                color: const Color(0xFF64748B),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: selected ? AppColors.primary : const Color(0xFF64748B),
                fontSize: selected
                    ? (compact ? 10.5 : 11.5)
                    : (compact ? 9.5 : 10.5),
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                letterSpacing: -0.1,
              ),
            ),
            if (selected) const SizedBox(height: 2),
          ],
        ),
      ),
    );
  }
}

class _CurvedNotchedBarPainter extends CustomPainter {
  const _CurvedNotchedBarPainter({
    required this.notchCenterX,
    required this.notchWidth,
    required this.notchDepth,
    required this.cornerRadius,
  });

  final double notchCenterX;
  final double notchWidth;
  final double notchDepth;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double r = cornerRadius;
    final double halfNotch = notchWidth / 2;

    // Clampe l'encoche pour qu'elle reste propre même sur les onglets extrêmes
    final double cx = notchCenterX.clamp(r + halfNotch * 0.55, w - r - halfNotch * 0.55);
    final double leftStart = (cx - halfNotch).clamp(r, w - r);
    final double rightEnd = (cx + halfNotch).clamp(r, w - r);

    final Path path = Path()
      ..moveTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(leftStart, 0)
      // Courbe descendante douce dans le berceau
      ..cubicTo(
        leftStart + (cx - leftStart) * 0.48,
        0,
        cx - halfNotch * 0.54,
        notchDepth,
        cx,
        notchDepth,
      )
      // Courbe remontante douce hors du berceau
      ..cubicTo(
        cx + halfNotch * 0.54,
        notchDepth,
        rightEnd - (rightEnd - cx) * 0.48,
        0,
        rightEnd,
        0,
      )
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();

    // Ombre douce sous la barre
    canvas.drawShadow(
      path,
      AppColors.primary.withValues(alpha: 0.22),
      16,
      false,
    );

    final Paint fillPaint = Paint()
      ..color = AppColors.surface
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final Paint borderPaint = Paint()
      ..color = AppColors.borderSubtle
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CurvedNotchedBarPainter oldDelegate) {
    return oldDelegate.notchCenterX != notchCenterX ||
        oldDelegate.notchWidth != notchWidth ||
        oldDelegate.notchDepth != notchDepth ||
        oldDelegate.cornerRadius != cornerRadius;
  }
}

/// Typographie de marque épurée « ScolaPay. » (Bleu Nuit + Bleu Cobalt + point Or IRIS),
/// sans bloc lourd, idéale pour l'AppBar mobile et l'en-tête du tiroir latéral.
class ScolaPayWordmark extends StatelessWidget {
  const ScolaPayWordmark({
    super.key,
    this.fontSize = 19,
    this.subtitle,
  });

  final double fontSize;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: subtitle != null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: <Widget>[
        RichText(
          text: TextSpan(
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              height: 1.05,
            ),
            children: const <InlineSpan>[
              TextSpan(
                text: 'Scola',
                style: TextStyle(color: AppColors.primary),
              ),
              TextSpan(
                text: 'Pay',
                style: TextStyle(color: AppColors.secondary),
              ),
              TextSpan(
                text: '.',
                style: TextStyle(color: AppColors.irisYellow),
              ),
            ],
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ],
    );
  }
}

/// Logo officiel de l'École IRIS (version horizontale transparente pour fonds sombres
/// ou version badge carré bleu nuit #001434 adaptable sur tout fond).
class IrisLogo extends StatelessWidget {
  const IrisLogo.horizontal({
    super.key,
    this.height = 28,
  }) : _isBadge = false,
       size = 0,
       radius = 0,
       borderColor = null;

  const IrisLogo.badge({
    super.key,
    this.size = 40,
    this.radius = 11,
    this.borderColor,
  }) : _isBadge = true,
       height = 0;

  static const String horizontalAsset = 'assets/images/iris_logo.png';
  static const String squareAsset = 'assets/images/iris_logo_square.png';

  final bool _isBadge;
  final double height;
  final double size;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    if (!_isBadge) {
      return Image.asset(
        horizontalAsset,
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: 'Logo École IRIS',
        errorBuilder: (_, _, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.school_rounded, color: AppColors.irisYellow, size: height),
            const SizedBox(width: 4),
            Text(
              'IRIS',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: height * 0.72,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? AppColors.irisYellow.withValues(alpha: 0.55),
          width: 1.3,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: 0.24),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(size * 0.08),
        child: Image.asset(
          squareAsset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          semanticLabel: 'Logo École IRIS',
          errorBuilder: (_, _, _) => Icon(
            Icons.school_rounded,
            color: AppColors.irisYellow,
            size: size * 0.52,
          ),
        ),
      ),
    );
  }
}

/// Emblème visuel officiel de ScolaPay intégrant le logo École IRIS
/// (squircle bleu nuit #001434 + logo IRIS + pastille € jaune solaire #FDC500).
class ScolaPayBrandMark extends StatelessWidget {
  const ScolaPayBrandMark({
    super.key,
    this.size = 56,
    this.badgeBorderColor = AppColors.background,
    this.showShadow = true,
  });

  final double size;
  final Color badgeBorderColor;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final double radius = size * 0.26;
    final double badgeSize = (size * 0.36).clamp(18.0, 28.0);

    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: AppColors.irisYellow.withValues(alpha: 0.55),
                width: 1.5,
              ),
              boxShadow: showShadow
                  ? <BoxShadow>[
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            clipBehavior: Clip.antiAlias,
            padding: EdgeInsets.all(size * 0.09),
            child: Image.asset(
              IrisLogo.squareAsset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              semanticLabel: 'Logo École IRIS',
              errorBuilder: (_, _, _) => Icon(
                Icons.school_rounded,
                size: size * 0.5,
                color: Colors.white,
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: badgeSize,
              height: badgeSize,
              decoration: BoxDecoration(
                color: AppColors.irisYellow,
                shape: BoxShape.circle,
                border: Border.all(color: badgeBorderColor, width: 2.2),
              ),
              child: Icon(
                Icons.euro_rounded,
                size: badgeSize * 0.58,
                color: AppColors.onIrisYellow,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Conteneur centré à largeur maximale adaptative (mobile, tablette, desktop web).
class AppPageContainer extends StatelessWidget {
  const AppPageContainer({
    super.key,
    required this.child,
    this.maxWidth = 1040,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    return Align(
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}

/// Carte moderne à élévation visible, bordure nette et léger soulèvement animé au survol.
class SurfaceCard extends StatefulWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = AppColors.surface,
    this.borderColor,
    this.radius = AppRadii.lg,
    this.onTap,
    this.showShadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;
  final bool showShadow;

  @override
  State<SurfaceCard> createState() => _SurfaceCardState();
}

class _SurfaceCardState extends State<SurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(widget.radius);
    final bool interactive = widget.onTap != null;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: interactive ? (_) => setState(() => _hovered = true) : null,
      onExit: interactive ? (_) => setState(() => _hovered = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: borderRadius,
          border: Border.all(
            color: _hovered
                ? (widget.borderColor ??
                    AppColors.secondary.withValues(alpha: 0.42))
                : (widget.borderColor ?? AppColors.borderCard),
            width: 1.1,
          ),
          boxShadow: !widget.showShadow
              ? null
              : (_hovered ? AppShadows.cardHover : AppShadows.cardSoft),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: interactive
              ? InkWell(
                  onTap: widget.onTap,
                  borderRadius: borderRadius,
                  hoverColor: AppColors.secondary.withValues(alpha: 0.025),
                  child: Padding(padding: widget.padding, child: widget.child),
                )
              : Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
  }
}

/// Pastille de statut moderne avec bordure fine et point/icône d'état.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
    this.onDark = false,
  });

  final String label;
  final StatusBadgeTone tone;
  final IconData? icon;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    final (Color bg, Color fg, Color border, Color dot) = onDark
        ? switch (tone) {
            StatusBadgeTone.success => (
              AppColors.successBright.withValues(alpha: 0.18),
              const Color(0xFFA7F3D0),
              AppColors.successBright.withValues(alpha: 0.35),
              AppColors.successBright,
            ),
            StatusBadgeTone.warning => (
              const Color(0xFFFBBF24).withValues(alpha: 0.18),
              const Color(0xFFFDE68A),
              const Color(0xFFFBBF24).withValues(alpha: 0.35),
              const Color(0xFFFBBF24),
            ),
            StatusBadgeTone.error => (
              const Color(0xFFF87171).withValues(alpha: 0.2),
              const Color(0xFFFECACA),
              const Color(0xFFF87171).withValues(alpha: 0.38),
              const Color(0xFFF87171),
            ),
            StatusBadgeTone.info => (
              Colors.white.withValues(alpha: 0.14),
              Colors.white,
              Colors.white.withValues(alpha: 0.24),
              AppColors.secondaryLight,
            ),
            StatusBadgeTone.neutral => (
              Colors.white.withValues(alpha: 0.12),
              Colors.white.withValues(alpha: 0.9),
              Colors.white.withValues(alpha: 0.2),
              Colors.white70,
            ),
          }
        : switch (tone) {
            StatusBadgeTone.success => (
              semantic.paymentValidatedContainer,
              semantic.onPaymentValidatedContainer,
              semantic.paymentValidated.withValues(alpha: 0.22),
              semantic.paymentValidated,
            ),
            StatusBadgeTone.warning => (
              semantic.paymentPendingContainer,
              semantic.onPaymentPendingContainer,
              semantic.paymentPending.withValues(alpha: 0.24),
              semantic.paymentPending,
            ),
            StatusBadgeTone.error => (
              scheme.errorContainer,
              scheme.onErrorContainer,
              scheme.error.withValues(alpha: 0.22),
              scheme.error,
            ),
            StatusBadgeTone.info => (
              scheme.secondaryContainer,
              scheme.onSecondaryContainer,
              scheme.secondary.withValues(alpha: 0.22),
              scheme.secondary,
            ),
            StatusBadgeTone.neutral => (
              AppColors.surfaceSubtle,
              AppColors.textSecondary,
              AppColors.border,
              AppColors.textMuted,
            ),
          };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13.5, color: fg),
            const SizedBox(width: 5),
          ] else ...<Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte héro fintech (dégradé bleu marine profond, halos subtils, barre animée et métriques).
class HeroBalanceCard extends StatelessWidget {
  const HeroBalanceCard({
    super.key,
    required this.eyebrow,
    required this.headlineValue,
    required this.progress,
    required this.metrics,
    this.badge,
    this.progressLabel,
    this.footer,
  });

  final String eyebrow;
  final String headlineValue;
  final double progress;
  final List<HeroMetricItem> metrics;
  final Widget? badge;
  final String? progressLabel;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int percent = (progress.clamp(0.0, 1.0) * 100).round();

    return Container(
      decoration: BoxDecoration(
        gradient: AppGradients.heroNavy,
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppShadows.cardElevated,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          // Halos lumineux géométriques discrets en arrière-plan
          Positioned(
            top: -54,
            right: -36,
            child: IgnorePointer(
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      AppColors.secondaryLight.withValues(alpha: 0.24),
                      AppColors.secondaryLight.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -70,
            left: -40,
            child: IgnorePointer(
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      AppColors.successBright.withValues(alpha: 0.14),
                      AppColors.successBright.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 360 ? 16 : 22,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      Text(
                        eyebrow,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      ?badge,
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    headlineValue,
                    style: AppTextStyles.amountHero(context),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TuitionProgressBar(
                        progress: progress,
                        height: 8,
                        onDark: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      progressLabel ?? '$percent %',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFA7F3D0),
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTextStyles.tabularDigits,
                      ),
                    ),
                  ],
                ),
                if (metrics.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      for (int i = 0; i < metrics.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  metrics[i].label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontSize: 11.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    metrics[i].value,
                                    style: AppTextStyles.amountMedium(
                                      context,
                                      color: metrics[i].highlight
                                          ? const Color(0xFF6EE7B7)
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                if (footer != null) ...<Widget>[
                  const SizedBox(height: 16),
                  footer!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HeroMetricItem {
  const HeroMetricItem({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;
}

/// Carte indicateur financier (KPI) moderne avec chiffres tabulaires.
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accentColor,
    this.subtitle,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? accentColor;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color effectiveAccent = accentColor ?? theme.colorScheme.primary;

    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: effectiveAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: effectiveAccent.withValues(alpha: 0.16),
                  ),
                ),
                child: Icon(icon, size: 19, color: effectiveAccent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: AppTextStyles.amountLarge(
                    context,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                ),
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: effectiveAccent,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Barre de progression animée à dégradé émeraude pour les paiements validés.
class TuitionProgressBar extends StatelessWidget {
  const TuitionProgressBar({
    super.key,
    required this.progress,
    this.height = 8,
    this.onDark = false,
  });

  final double progress;
  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final double clamped = progress.clamp(0.0, 1.0);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: clamped),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double animatedValue, _) {
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: onDark
                ? Colors.white.withValues(alpha: 0.16)
                : AppColors.primaryContainer.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(height),
          ),
          clipBehavior: Clip.antiAlias,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: animatedValue,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: onDark
                      ? AppGradients.progressSuccessOnDark
                      : AppGradients.progressSuccess,
                  borderRadius: BorderRadius.circular(height),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// En-tête de section épuré avec compteur optionnel et action à droite.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
  });

  final String title;
  final int? count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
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
                    color: AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    '$count',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Barre de recherche moderne avec fond blanc net, bordure visible et ombre calibrée.
class ModernSearchBar extends StatelessWidget {
  const ModernSearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(13),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hintText,
          filled: true,
          fillColor: AppColors.surface,
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  tooltip: 'Effacer',
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                  icon: const Icon(Icons.close_rounded, size: 18),
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.border, width: 1.2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.border, width: 1.2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: AppColors.secondary,
              width: 1.8,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
        ),
      ),
    );
  }
}

class FilterPillOption<T> {
  const FilterPillOption({
    required this.value,
    required this.label,
    this.count,
  });

  final T value;
  final String label;
  final int? count;
}

/// Barre horizontale de filtres en pastilles modernes.
class FilterPillBar<T> extends StatelessWidget {
  const FilterPillBar({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
  });

  final List<FilterPillOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < options.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (BuildContext context) {
                final FilterPillOption<T> opt = options[i];
                final bool selected = opt.value == selectedValue;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(
                      color: selected
                          ? AppColors.primary
                          : AppColors.border,
                      width: 1.1,
                    ),
                    boxShadow: selected
                        ? <BoxShadow>[
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.24),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : <BoxShadow>[
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelected(opt.value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              opt.label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: selected
                                    ? Colors.white
                                    : AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (opt.count != null) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? Colors.white.withValues(alpha: 0.18)
                                      : AppColors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.pill,
                                  ),
                                ),
                                child: Text(
                                  '${opt.count}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Bannière d'erreur harmonisée pour les formulaires et modales.
class FormErrorBanner extends StatelessWidget {
  const FormErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.error_outline_rounded,
            size: 19,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Intitulé discret de section interne dans un formulaire moderne.
class FormSectionLabel extends StatelessWidget {
  const FormSectionLabel({
    super.key,
    required this.title,
    this.icon,
  });

  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 14, color: AppColors.secondary),
            const SizedBox(width: 6),
          ],
          Text(
            title.toUpperCase(),
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    );
  }
}

/// Disposition adaptative de 2 champs côte à côte sur desktop/tablette, empilés sur mobile.
class FormTwoColumnRow extends StatelessWidget {
  const FormTwoColumnRow({
    super.key,
    required this.left,
    required this.right,
    this.spacing = 12,
  });

  final Widget left;
  final Widget right;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth >= 440) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: left),
              SizedBox(width: spacing),
              Expanded(child: right),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            left,
            SizedBox(height: spacing),
            right,
          ],
        );
      },
    );
  }
}

/// Variantes visuelles du bouton pilule tactile `ScolaPayPillButton`
/// (inspiré du modèle pilule 3D brillant avec pastille circulaire blanche flottante à droite).
enum ScolaPayPillVariant {
  /// Bleu royal/nuit École IRIS (`#001C52 → #0036B1 → #1C5AE8`) — actions principales.
  primary,

  /// Jaune solaire École IRIS (`#F2B500 → #FDC500 → #FFE052`) — mise en avant institutionnelle.
  irisGold,

  /// Vert validation (`#1C8B56 → #26A769 → #34C47D`) — validation de paiements.
  success,

  /// Rouge alerte (`#A81818 → #C81E1E → #E03535`) — confirmations destructives.
  danger,
}

/// Bouton pilule tactile à relief subtil et pastille circulaire blanche flottante à droite.
class ScolaPayPillButton extends StatefulWidget {
  const ScolaPayPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.variant = ScolaPayPillVariant.primary,
    this.loading = false,
    this.expand = false,
    this.compact = false,
    this.height,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final ScolaPayPillVariant variant;
  final bool loading;
  final bool expand;
  final bool compact;
  final double? height;

  @override
  State<ScolaPayPillButton> createState() => _ScolaPayPillButtonState();
}

class _ScolaPayPillButtonState extends State<ScolaPayPillButton> {
  bool _hovered = false;
  bool _pressed = false;

  (List<Color> idle, List<Color> hover, Color border, Color glow, Color fg, Color iconColor)
  _resolvePalette() {
    return switch (widget.variant) {
      ScolaPayPillVariant.primary => (
        const <Color>[Color(0xFF00246B), Color(0xFF003ECC), Color(0xFF2962FF)],
        const <Color>[Color(0xFF002D85), Color(0xFF0B4CE6), Color(0xFF3B76FF)],
        const Color(0xFF00205E),
        const Color(0xFF0036B1),
        Colors.white,
        AppColors.primary,
      ),
      ScolaPayPillVariant.irisGold => (
        const <Color>[Color(0xFFEDB200), Color(0xFFFDC500), Color(0xFFFFDC52)],
        const <Color>[Color(0xFFF5BC00), Color(0xFFFFD01A), Color(0xFFFFE575)],
        const Color(0xFFC99700),
        AppColors.irisYellow,
        AppColors.onIrisYellow,
        AppColors.primary,
      ),
      ScolaPayPillVariant.success => (
        const <Color>[Color(0xFF1A8A54), Color(0xFF26A769), Color(0xFF36C27D)],
        const <Color>[Color(0xFF1F9A5F), Color(0xFF2DB875), Color(0xFF43D18A)],
        const Color(0xFF147244),
        AppColors.success,
        Colors.white,
        const Color(0xFF157A49),
      ),
      ScolaPayPillVariant.danger => (
        const <Color>[Color(0xFFA61717), Color(0xFFC81E1E), Color(0xFFE03A3A)],
        const <Color>[Color(0xFFB81B1B), Color(0xFFD62727), Color(0xFFEB4D4D)],
        const Color(0xFF8C1313),
        AppColors.error,
        Colors.white,
        AppColors.error,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null && !widget.loading;
    final double effectiveHeight = widget.height ?? (widget.compact ? 42 : 52);
    final double circleSize = (effectiveHeight - 10).clamp(28.0, 42.0);
    final double rightInset = widget.compact ? 5 : 6;
    final double leftPadding = widget.compact ? 18 : 24;

    final (
      List<Color> idleColors,
      List<Color> hoverColors,
      Color borderColor,
      Color glowColor,
      Color fgColor,
      Color iconColor,
    ) = _resolvePalette();

    final Widget circleBadge = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      width: circleSize,
      height: circleSize,
      decoration: BoxDecoration(
        color: enabled || widget.loading
            ? Colors.white
            : Colors.white.withValues(alpha: 0.72),
        shape: BoxShape.circle,
        boxShadow: enabled || widget.loading
            ? <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: _hovered ? 0.28 : 0.2),
                  blurRadius: _hovered ? 10 : 7,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        child: widget.loading
            ? SizedBox(
                key: const ValueKey<String>('spinner'),
                width: circleSize * 0.46,
                height: circleSize * 0.46,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: iconColor,
                ),
              )
            : AnimatedSlide(
                key: const ValueKey<String>('icon'),
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOutCubic,
                offset: _hovered && enabled
                    ? const Offset(0.1, 0)
                    : Offset.zero,
                child: Icon(
                  widget.icon,
                  size: widget.compact ? 16 : 19,
                  color: enabled ? iconColor : AppColors.textMuted,
                ),
              ),
      ),
    );

    final Widget labelWidget = Text(
      widget.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: enabled || widget.loading ? fgColor : AppColors.textMuted,
        fontSize: widget.compact ? 13.5 : 15,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
      ),
    );

    final Widget content = widget.expand
        ? Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: circleSize + 20),
                child: labelWidget,
              ),
              Positioned(right: rightInset, child: circleBadge),
            ],
          )
        : Padding(
            padding: EdgeInsets.only(left: leftPadding, right: rightInset),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Flexible(child: labelWidget),
                SizedBox(width: widget.compact ? 11 : 16),
                circleBadge,
              ],
            ),
          );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          height: effectiveHeight,
          width: widget.expand ? double.infinity : null,
          transform: Matrix4.translationValues(
            0,
            _pressed ? 1.0 : (_hovered && enabled ? -1.5 : 0.0),
            0,
          ),
          decoration: BoxDecoration(
            gradient: enabled || widget.loading
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: _hovered && enabled ? hoverColors : idleColors,
                  )
                : null,
            color: enabled || widget.loading ? null : AppColors.borderCard,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: enabled || widget.loading
                  ? borderColor.withValues(alpha: 0.72)
                  : AppColors.border,
              width: 1.1,
            ),
            boxShadow: enabled || widget.loading
                ? <BoxShadow>[
                    BoxShadow(
                      color: glowColor.withValues(
                        alpha: _pressed ? 0.2 : (_hovered ? 0.42 : 0.28),
                      ),
                      blurRadius: _pressed ? 10 : (_hovered ? 24 : 16),
                      spreadRadius: -2,
                      offset: Offset(0, _pressed ? 3 : (_hovered ? 10 : 7)),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: widget.expand ? StackFit.expand : StackFit.passthrough,
            alignment: Alignment.center,
            children: <Widget>[
              // Reflet interne lumineux en bordure supérieure (effet 3D brillant)
              if (enabled || widget.loading)
                Positioned(
                  top: 0,
                  left: 10,
                  right: 10,
                  child: Container(
                    height: 1.4,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.42),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? widget.onPressed : null,
                  splashColor: Colors.white.withValues(alpha: 0.16),
                  highlightColor: Colors.white.withValues(alpha: 0.08),
                  child: SizedBox(
                    height: effectiveHeight,
                    child: Center(widthFactor: widget.expand ? null : 1, child: content),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pied de formulaire harmonisé avec séparation fine et bouton pilule tactile animé.
class FormActionFooter extends StatelessWidget {
  const FormActionFooter({
    super.key,
    required this.onCancel,
    required this.submitLabel,
    required this.onSubmit,
    this.cancelLabel = 'Annuler',
    this.submitting = false,
    this.accentColor,
    this.submitIcon,
  });

  final VoidCallback? onCancel;
  final String cancelLabel;
  final String submitLabel;
  final VoidCallback? onSubmit;
  final bool submitting;
  final Color? accentColor;
  final IconData? submitIcon;

  ScolaPayPillVariant _resolveVariant() {
    if (accentColor == null) {
      return ScolaPayPillVariant.primary;
    }
    if (accentColor == AppColors.success) {
      return ScolaPayPillVariant.success;
    }
    if (accentColor == AppColors.error) {
      return ScolaPayPillVariant.danger;
    }
    if (accentColor == AppColors.irisYellow) {
      return ScolaPayPillVariant.irisGold;
    }
    return ScolaPayPillVariant.primary;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Divider(height: 1),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
                onPressed: submitting ? null : onCancel,
                child: Text(cancelLabel),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ScolaPayPillButton(
                label: submitLabel,
                icon: submitIcon ?? Icons.arrow_forward_rounded,
                variant: _resolveVariant(),
                loading: submitting,
                expand: true,
                compact: true,
                height: 44,
                onPressed: submitting ? null : onSubmit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Champ sélecteur de date tactile avec état de survol dynamique et ombre subtile.
class FormDatePickerField extends StatefulWidget {
  const FormDatePickerField({
    super.key,
    required this.label,
    required this.formattedDate,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final String formattedDate;
  final VoidCallback onTap;
  final bool enabled;

  @override
  State<FormDatePickerField> createState() => _FormDatePickerFieldState();
}

class _FormDatePickerFieldState extends State<FormDatePickerField> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: widget.enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: widget.enabled ? (_) => setState(() => _hovered = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: widget.enabled ? AppColors.surface : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _hovered
                ? AppColors.secondary
                : (widget.enabled ? AppColors.border : AppColors.borderSubtle),
            width: _hovered ? 1.5 : 1.2,
          ),
          boxShadow: _hovered ? AppShadows.inputFocus : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.enabled ? widget.onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          widget.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          widget.formattedDate,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.edit_calendar_outlined,
                    size: 17,
                    color: _hovered ? AppColors.secondary : AppColors.textMuted,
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

/// Modale moderne adaptative avec animation d'entrée fluide, flou d'arrière-plan et ombre profonde.
Future<T?> showModernFormModal<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  IconData? icon,
  Color? iconColor,
  double maxWidth = 600,
  EdgeInsetsGeometry? contentPadding,
  bool wrapInScrollView = true,
  bool barrierDismissible = true,
  required Widget Function(BuildContext modalContext) builder,
}) {
  final bool isWide = MediaQuery.sizeOf(context).width >= 640;

  Widget buildContent(BuildContext modalContext) {
    final ThemeData theme = Theme.of(modalContext);
    final Color effectiveIconColor = iconColor ?? AppColors.primary;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: isWide ? 0 : MediaQuery.viewInsetsOf(modalContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // En-tête teinté avec icône encadrée et bouton fermer rond
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF6F9FE),
                border: const Border(
                  bottom: BorderSide(color: AppColors.borderSubtle),
                ),
                borderRadius: isWide
                    ? const BorderRadius.vertical(top: Radius.circular(22))
                    : const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: <Widget>[
                  if (!isWide)
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(top: 12, bottom: 4),
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      isWide ? 20 : 12,
                      16,
                      16,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        if (icon != null) ...<Widget>[
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: effectiveIconColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: effectiveIconColor.withValues(
                                  alpha: 0.24,
                                ),
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: effectiveIconColor.withValues(
                                    alpha: 0.12,
                                  ),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(
                              icon,
                              color: effectiveIconColor,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                title,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              if (subtitle != null) ...<Widget>[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: AppColors.surface,
                          shape: const CircleBorder(
                            side: BorderSide(color: AppColors.borderCard),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.of(modalContext).pop(),
                            child: const SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: wrapInScrollView
                  ? SingleChildScrollView(
                      padding:
                          contentPadding ??
                          const EdgeInsets.fromLTRB(24, 20, 24, 22),
                      child: builder(modalContext),
                    )
                  : Padding(
                      padding: contentPadding ?? EdgeInsets.zero,
                      child: builder(modalContext),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  if (isWide) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: title,
      barrierColor: AppColors.primaryDark.withValues(alpha: 0.44),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (BuildContext dialogContext, _, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.88,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.borderCard, width: 1.2),
                  boxShadow: AppShadows.modalDialog,
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: AppColors.surface,
                  child: buildContent(dialogContext),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (
        BuildContext context,
        Animation<double> animation,
        Animation<double> secondaryAnimation,
        Widget child,
      ) {
        final CurvedAnimation curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 3.5 * curved.value,
            sigmaY: 3.5 * curved.value,
          ),
          child: FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.03),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: barrierDismissible,
    enableDrag: barrierDismissible,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.92,
    ),
    builder: buildContent,
  );
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 26, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...<Widget>[
                const SizedBox(height: 20),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: AppColors.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 30,
                  color: theme.colorScheme.error,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Une erreur est survenue',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (onRetry != null) ...<Widget>[
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Réessayer'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Boîte de dialogue moderne exigeant un motif obligatoire (1..300 car.).
Future<String?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String description,
  required String confirmLabel,
  String reasonLabel = 'Motif (obligatoire)',
  String reasonHint = 'Précisez la raison de cette opération...',
  bool isDestructive = false,
}) async {
  return showModernFormModal<String>(
    context,
    title: title,
    icon: isDestructive
        ? Icons.warning_amber_rounded
        : Icons.fact_check_outlined,
    iconColor: isDestructive ? AppColors.error : AppColors.primary,
    builder: (BuildContext modalContext) {
      return _ReasonDialogBody(
        description: description,
        confirmLabel: confirmLabel,
        reasonLabel: reasonLabel,
        reasonHint: reasonHint,
        isDestructive: isDestructive,
      );
    },
  );
}

class _ReasonDialogBody extends StatefulWidget {
  const _ReasonDialogBody({
    required this.description,
    required this.confirmLabel,
    required this.reasonLabel,
    required this.reasonHint,
    required this.isDestructive,
  });

  final String description;
  final String confirmLabel;
  final String reasonLabel;
  final String reasonHint;
  final bool isDestructive;

  @override
  State<_ReasonDialogBody> createState() => _ReasonDialogBodyState();
}

class _ReasonDialogBodyState extends State<_ReasonDialogBody> {
  final TextEditingController _controller = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: widget.isDestructive
                  ? scheme.errorContainer.withValues(alpha: 0.6)
                  : AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              widget.description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: widget.isDestructive
                    ? scheme.onErrorContainer
                    : AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _controller,
            maxLines: 3,
            maxLength: 300,
            validator: (String? v) => AppValidators.requiredText(
              v,
              fieldName: 'Le motif',
              maxLength: 300,
            ),
            decoration: InputDecoration(
              labelText: widget.reasonLabel,
              hintText: widget.reasonHint,
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 16),
          FormActionFooter(
            onCancel: () => Navigator.of(context).pop(),
            submitLabel: widget.confirmLabel,
            accentColor: widget.isDestructive ? scheme.error : null,
            submitIcon: widget.isDestructive
                ? Icons.warning_amber_rounded
                : Icons.check_rounded,
            onSubmit: () {
              if (_formKey.currentState?.validate() ?? false) {
                Navigator.of(context).pop(_controller.text.trim());
              }
            },
          ),
        ],
      ),
    );
  }
}

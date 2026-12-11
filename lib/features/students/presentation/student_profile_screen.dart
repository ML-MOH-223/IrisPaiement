import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';

/// Espace Étudiant : consultation moderne du profil et déconnexion.
class StudentProfileScreen extends ConsumerWidget {
  const StudentProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppUser? user = ref.watch(currentUserProvider).value;
    final AsyncValue<Student?> studentAsync = ref.watch(
      currentStudentProfileProvider,
    );
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: studentAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object err, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(err).message,
        ),
        data: (Student? student) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            children: <Widget>[
              AppPageContainer(
                maxWidth: 640,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // En-tête profil bleu marine moderne
                    Container(
                      decoration: BoxDecoration(
                        gradient: AppGradients.heroNavy,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: AppShadows.cardElevated,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 28,
                      ),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 74,
                            height: 74,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.28),
                                width: 2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              student?.initials ?? 'ET',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            student?.fullName ?? user?.fullName ?? 'Étudiant',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            user?.email ?? student?.email ?? '',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const StatusBadge(
                            label: 'Espace Étudiant',
                            tone: StatusBadgeTone.info,
                            onDark: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (student != null)
                      SurfaceCard(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: <Widget>[
                            _InfoRow(
                              icon: Icons.badge_outlined,
                              label: 'Numéro étudiant',
                              value: student.studentNumber,
                            ),
                            const Divider(indent: 68, endIndent: 16, height: 1),
                            _InfoRow(
                              icon: Icons.school_outlined,
                              label: 'Filière / Classe',
                              value: student.program ?? 'Non renseignée',
                            ),
                            const Divider(indent: 68, endIndent: 16, height: 1),
                            _InfoRow(
                              icon: Icons.calendar_month_outlined,
                              label: 'Année scolaire',
                              value: student.academicYear,
                            ),
                            const Divider(indent: 68, endIndent: 16, height: 1),
                            _InfoRow(
                              icon: Icons.phone_outlined,
                              label: 'Téléphone',
                              value: student.phone ?? 'Non renseigné',
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    SurfaceCard(
                      color: AppColors.surfaceSubtle.withValues(alpha: 0.65),
                      showShadow: false,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Pour mettre à jour vos coordonnées scolaires, contactez l’administration de votre établissement.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(
                          color: theme.colorScheme.error.withValues(alpha: 0.5),
                        ),
                      ),
                      onPressed: () => signOutCleanly(ref),
                      icon: const Icon(Icons.logout_rounded, size: 19),
                      label: const Text('Se déconnecter'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.secondaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: AppColors.secondary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

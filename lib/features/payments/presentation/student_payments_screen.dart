import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/receipts/presentation/receipt_viewer_screen.dart';

/// Espace Étudiant : historique moderne des paiements en lecture seule.
class StudentPaymentsScreen extends ConsumerWidget {
  const StudentPaymentsScreen({super.key});

  IconData _methodIcon(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.bankTransfer => Icons.account_balance_outlined,
      PaymentMethod.card => Icons.credit_card_rounded,
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.check => Icons.receipt_outlined,
      PaymentMethod.other => Icons.swap_horiz_rounded,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Payment>> paymentsAsync = ref.watch(
      currentStudentPaymentsProvider,
    );
    final List<Receipt> receipts =
        ref.watch(currentStudentReceiptsProvider).value ?? const <Receipt>[];
    final Map<String, Receipt> receiptMap = <String, Receipt>{
      for (final Receipt r in receipts) r.paymentId: r,
    };

    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: ShellDrawerScope.appBarLeading(context),
        title: const Text('Historique des paiements'),
      ),
      body: paymentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(error).message,
          onRetry: () => ref.invalidate(currentStudentPaymentsProvider),
        ),
        data: (List<Payment> payments) {
          if (payments.isEmpty) {
            return const EmptyStateView(
              icon: Icons.payments_outlined,
              title: 'Aucun paiement enregistré',
              subtitle:
                  'Vos versements validés par l’administration apparaîtront ici avec leur référence et leur reçu PDF.',
            );
          }

          final int totalValidatedCents = payments
              .where((Payment p) => p.isValidated)
              .fold<int>(0, (int sum, Payment p) => sum + p.amountCents);
          final int validatedCount = payments
              .where((Payment p) => p.isValidated)
              .length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: <Widget>[
              AppPageContainer(
                maxWidth: 920,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Bandeau récapitulatif des versements validés
                    SurfaceCard(
                      color: semantic.paymentValidatedContainer.withValues(
                        alpha: 0.6,
                      ),
                      borderColor: semantic.paymentValidated.withValues(
                        alpha: 0.24,
                      ),
                      showShadow: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: semantic.paymentValidated.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              Icons.verified_outlined,
                              color: semantic.paymentValidated,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Total des paiements validés',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantic.onPaymentValidatedContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '$validatedCount versement(s) confirmé(s)',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantic.onPaymentValidatedContainer
                                        .withValues(alpha: 0.8),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 126),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                CurrencyFormatter.formatCents(
                                  totalValidatedCents,
                                ),
                                style: AppTextStyles.amountLarge(
                                  context,
                                  color: semantic.paymentValidated,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...payments.map((Payment payment) {
                      final Receipt? receipt = receiptMap[payment.id];

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SurfaceCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: payment.isValidated
                                          ? semantic.paymentValidatedContainer
                                          : AppColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Icon(
                                      _methodIcon(payment.method),
                                      size: 21,
                                      color: payment.isValidated
                                          ? semantic.paymentValidated
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          CurrencyFormatter.formatCents(
                                            payment.amountCents,
                                          ),
                                          style: AppTextStyles.amountLarge(
                                            context,
                                            color: payment.isValidated
                                                ? semantic.paymentValidated
                                                : AppColors.textMuted,
                                            strikethrough: payment.isCancelled,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${payment.method.label} • ${AppDateFormatter.formatDate(payment.paidAt)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        Text(
                                          'Réf. ${payment.reference}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: AppColors.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  StatusBadge(
                                    label: payment.status.label,
                                    tone: payment.isValidated
                                        ? StatusBadgeTone.success
                                        : StatusBadgeTone.neutral,
                                  ),
                                ],
                              ),
                              if (payment.isValidated &&
                                  receipt != null &&
                                  receipt.isReady) ...<Widget>[
                                const SizedBox(height: 12),
                                const Divider(height: 1),
                                const SizedBox(height: 10),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.tonalIcon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor:
                                          AppColors.secondaryContainer,
                                      foregroundColor: AppColors.secondary,
                                      minimumSize: const Size(0, 40),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => ReceiptViewerScreen(
                                            receipt: receipt,
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Télécharger le reçu'),
                                  ),
                                ),
                              ] else if (payment.isValidated &&
                                  payment.receiptStatus ==
                                      ReceiptStatus.pending) ...<Widget>[
                                const SizedBox(height: 10),
                                Row(
                                  children: <Widget>[
                                    const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Reçu PDF en cours de génération...',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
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

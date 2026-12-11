import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';

/// Aperçu, impression et partage moderne d'un reçu PDF téléchargé depuis Firebase Storage.
class ReceiptViewerScreen extends ConsumerStatefulWidget {
  const ReceiptViewerScreen({
    super.key,
    required this.receipt,
  });

  final Receipt receipt;

  @override
  ConsumerState<ReceiptViewerScreen> createState() =>
      _ReceiptViewerScreenState();
}

class _ReceiptViewerScreenState extends ConsumerState<ReceiptViewerScreen> {
  Future<Uint8List>? _pdfFuture;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  void _loadPdf() {
    setState(() {
      _pdfFuture = ref
          .read(receiptRepositoryProvider)
          .downloadReceiptPdf(widget.receipt);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('Reçu ${widget.receipt.receiptNumber}'),
      ),
      body: Column(
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(
                bottom: BorderSide(color: AppColors.borderSubtle),
              ),
            ),
            child: AppPageContainer(
              maxWidth: 920,
              child: Row(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: semantic.paymentValidatedContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.verified_rounded,
                      size: 19,
                      color: semantic.paymentValidated,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Réf. ${widget.receipt.paymentReference}',
                          style: theme.textTheme.labelLarge,
                        ),
                        Text(
                          'Émis le ${AppDateFormatter.formatDate(widget.receipt.issuedAt)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    CurrencyFormatter.formatCents(widget.receipt.amountCents),
                    style: AppTextStyles.amountMedium(
                      context,
                      color: semantic.paymentValidated,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<Uint8List>(
              future: _pdfFuture,
              builder:
                  (BuildContext context, AsyncSnapshot<Uint8List> snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      final AppFailure failure =
                          FirebaseErrorMapper.fromException(snapshot.error!);
                      return ErrorStateView(
                        message: failure.message,
                        onRetry: _loadPdf,
                      );
                    }

                    final Uint8List pdfBytes = snapshot.data!;
                    return PdfPreview(
                      build: (_) async => pdfBytes,
                      pdfFileName: '${widget.receipt.receiptNumber}.pdf',
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                    );
                  },
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte réutilisable moderne d'un reçu (espace Étudiant et espace Administration).
class ReceiptListCard extends StatelessWidget {
  const ReceiptListCard({
    super.key,
    required this.receipt,
    this.studentName,
    this.onOpenPdf,
    this.onRetryGeneration,
    this.isRetrying = false,
  });

  final Receipt receipt;
  final String? studentName;
  final VoidCallback? onOpenPdf;
  final VoidCallback? onRetryGeneration;
  final bool isRetrying;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    final (StatusBadgeTone tone, IconData icon) = switch (receipt.status) {
      ReceiptStatus.ready => (
        StatusBadgeTone.success,
        Icons.check_circle_outline_rounded,
      ),
      ReceiptStatus.pending => (
        StatusBadgeTone.warning,
        Icons.hourglass_top_rounded,
      ),
      ReceiptStatus.failed => (
        StatusBadgeTone.error,
        Icons.error_outline_rounded,
      ),
      ReceiptStatus.voided => (
        StatusBadgeTone.neutral,
        Icons.cancel_outlined,
      ),
    };

    return SurfaceCard(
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
                  color: receipt.isReady
                      ? semantic.paymentValidatedContainer
                      : receipt.isFailed
                      ? AppColors.errorContainer
                      : AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  size: 22,
                  color: receipt.isReady
                      ? semantic.paymentValidated
                      : receipt.isFailed
                      ? AppColors.error
                      : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      receipt.receiptNumber,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Réf. ${receipt.paymentReference} • ${AppDateFormatter.formatDate(receipt.issuedAt)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (studentName != null) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        studentName!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(
                label: receipt.status.label,
                tone: tone,
                icon: icon,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: <Widget>[
                Text(
                  CurrencyFormatter.formatCents(receipt.amountCents),
                  style: AppTextStyles.amountLarge(
                    context,
                    color: receipt.isVoided
                        ? AppColors.textMuted
                        : semantic.paymentValidated,
                    strikethrough: receipt.isVoided,
                  ),
                ),
                if (receipt.isReady && onOpenPdf != null)
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.secondaryContainer,
                      foregroundColor: AppColors.secondary,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: onOpenPdf,
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('Voir le PDF'),
                  )
                else if ((receipt.isFailed ||
                        receipt.status == ReceiptStatus.pending) &&
                    onRetryGeneration != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: isRetrying ? null : onRetryGeneration,
                    icon: isRetrying
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Régénérer'),
                  )
                else if (receipt.status == ReceiptStatus.pending)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Génération en cours...',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (receipt.isFailed && receipt.lastError != null) ...<Widget>[
            const SizedBox(height: 10),
            FormErrorBanner(message: 'Erreur : ${receipt.lastError}'),
          ],
          if (receipt.isVoided && receipt.voidReason != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Annulé : ${receipt.voidReason}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

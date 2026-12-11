import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/receipts/presentation/receipt_viewer_screen.dart';

/// Espace Étudiant : consultation et téléchargement moderne des reçus PDF uniquement.
class StudentReceiptsScreen extends ConsumerWidget {
  const StudentReceiptsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Receipt>> receiptsAsync = ref.watch(
      currentStudentReceiptsProvider,
    );

    return Scaffold(
      appBar: AppBar(
        leading: ShellDrawerScope.appBarLeading(context),
        title: const Text('Mes reçus'),
      ),
      body: receiptsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(error).message,
          onRetry: () => ref.invalidate(currentStudentReceiptsProvider),
        ),
        data: (List<Receipt> receipts) {
          if (receipts.isEmpty) {
            return const EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'Aucun reçu disponible',
              subtitle:
                  'Vos reçus PDF officiels apparaîtront ici automatiquement après chaque paiement enregistré par l’administration.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            itemCount: receipts.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (BuildContext context, int index) {
              final Receipt receipt = receipts[index];
              return AppPageContainer(
                maxWidth: 920,
                child: ReceiptListCard(
                  receipt: receipt,
                  onOpenPdf: receipt.isReady
                      ? () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ReceiptViewerScreen(receipt: receipt),
                            ),
                          );
                        }
                      : null,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

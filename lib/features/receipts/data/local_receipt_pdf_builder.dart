import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';

/// Données consolidées nécessaires à la génération locale d'un reçu PDF officiel.
class LocalReceiptPdfData {
  const LocalReceiptPdfData({
    required this.receipt,
    required this.studentFullName,
    required this.studentNumber,
    required this.studentEmail,
    required this.academicYear,
    required this.feeLabel,
    required this.paymentMethod,
    required this.paidAt,
    required this.feeTotalAmountCents,
    required this.feePaidAmountCents,
    this.studentProgram,
    this.paymentNotes,
  });

  final Receipt receipt;
  final String studentFullName;
  final String studentNumber;
  final String studentEmail;
  final String? studentProgram;
  final String academicYear;
  final String feeLabel;
  final PaymentMethod paymentMethod;
  final DateTime paidAt;
  final int feeTotalAmountCents;
  final int feePaidAmountCents;
  final String? paymentNotes;
}

/// Génère un reçu PDF officiel aux couleurs de l'École IRIS / ScolaPay
/// côté client (utilisé en mode Spark sans Cloud Functions / Firebase Storage).
abstract final class LocalReceiptPdfBuilder {
  static final PdfColor _irisNavy = PdfColor.fromHex('#071739');
  static final PdfColor _irisGold = PdfColor.fromHex('#F5B800');
  static final PdfColor _irisBlue = PdfColor.fromHex('#1D4ED8');
  static final PdfColor _emerald = PdfColor.fromHex('#0F766E');
  static final PdfColor _emeraldBg = PdfColor.fromHex('#ECFDF5');
  static final PdfColor _slateText = PdfColor.fromHex('#1E293B');
  static final PdfColor _mutedText = PdfColor.fromHex('#64748B');
  static final PdfColor _surfaceBg = PdfColor.fromHex('#F8FAFC');
  static final PdfColor _border = PdfColor.fromHex('#E2E8F0');

  static Future<Uint8List> build(LocalReceiptPdfData data) async {
    final pw.Document doc = pw.Document(
      title: 'Recu ${data.receipt.receiptNumber}',
      author: 'Ecole IRIS - ScolaPay',
      subject: 'Recu officiel de paiement de scolarite',
    );

    final int remainingCents =
        (data.feeTotalAmountCents - data.feePaidAmountCents)
            .clamp(0, data.feeTotalAmountCents);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              // En-tête IRIS Navy + liseré Or
              pw.Container(
                padding: const pw.EdgeInsets.all(22),
                decoration: pw.BoxDecoration(
                  color: _irisNavy,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(10),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: <pw.Widget>[
                        pw.Row(
                          children: <pw.Widget>[
                            pw.Container(
                              width: 8,
                              height: 22,
                              color: _irisGold,
                            ),
                            pw.SizedBox(width: 10),
                            pw.Text(
                              'ECOLE IRIS — SCOLAPAY',
                              style: pw.TextStyle(
                                color: PdfColors.white,
                                fontSize: 16,
                                fontWeight: pw.FontWeight.bold,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text(
                          'Recu officiel de paiement de frais de scolarite',
                          style: const pw.TextStyle(
                            color: PdfColors.grey300,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: <pw.Widget>[
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: pw.BoxDecoration(
                            color: _irisGold,
                            borderRadius: const pw.BorderRadius.all(
                              pw.Radius.circular(20),
                            ),
                          ),
                          child: pw.Text(
                            'PAIEMENT VALIDE',
                            style: pw.TextStyle(
                              color: _irisNavy,
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        pw.Text(
                          _safeText(data.receipt.receiptNumber),
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Emis le ${_formatDate(data.receipt.issuedAt)}',
                          style: const pw.TextStyle(
                            color: PdfColors.grey300,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 22),

              // Bloc Étudiant + Montant mis en avant
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Expanded(
                    flex: 3,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(14),
                      decoration: pw.BoxDecoration(
                        color: _surfaceBg,
                        border: pw.Border.all(color: _border),
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(8),
                        ),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: <pw.Widget>[
                          pw.Text(
                            'ETUDIANT',
                            style: pw.TextStyle(
                              color: _irisBlue,
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                          pw.SizedBox(height: 6),
                          pw.Text(
                            _safeText(data.studentFullName),
                            style: pw.TextStyle(
                              color: _slateText,
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          _infoLine('Matricule', data.studentNumber),
                          _infoLine('Annee scolaire', data.academicYear),
                          if (data.studentProgram != null &&
                              data.studentProgram!.trim().isNotEmpty)
                            _infoLine('Formation', data.studentProgram!),
                          _infoLine('E-mail', data.studentEmail),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                    flex: 2,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(16),
                      decoration: pw.BoxDecoration(
                        color: _emeraldBg,
                        border: pw.Border.all(color: _emerald, width: 1.2),
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(8),
                        ),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: <pw.Widget>[
                          pw.Text(
                            'MONTANT REGLE',
                            style: pw.TextStyle(
                              color: _emerald,
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                          pw.SizedBox(height: 8),
                          pw.Text(
                            _formatAmount(data.receipt.amountCents),
                            style: pw.TextStyle(
                              color: _emerald,
                              fontSize: 20,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 8),
                          pw.Text(
                            'Date : ${_formatDate(data.paidAt)}',
                            style: pw.TextStyle(
                              color: _slateText,
                              fontSize: 9.5,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'Mode : ${_safeText(data.paymentMethod.label)}',
                            style: pw.TextStyle(
                              color: _slateText,
                              fontSize: 9.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 22),

              // Tableau détail de l'opération
              pw.Text(
                'DETAIL DU PAIEMENT',
                style: pw.TextStyle(
                  color: _irisNavy,
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Table(
                border: pw.TableBorder.all(color: _border, width: 0.8),
                columnWidths: const <int, pw.TableColumnWidth>{
                  0: pw.FlexColumnWidth(2.4),
                  1: pw.FlexColumnWidth(1.5),
                  2: pw.FlexColumnWidth(1.3),
                },
                children: <pw.TableRow>[
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: _irisNavy),
                    children: <pw.Widget>[
                      _tableHeader('Libelle des frais'),
                      _tableHeader('Reference'),
                      _tableHeader('Montant', alignRight: true),
                    ],
                  ),
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColors.white),
                    children: <pw.Widget>[
                      _tableCell(_safeText(data.feeLabel)),
                      _tableCell(_safeText(data.receipt.paymentReference)),
                      _tableCell(
                        _formatAmount(data.receipt.amountCents),
                        alignRight: true,
                        bold: true,
                      ),
                    ],
                  ),
                ],
              ),

              if (data.paymentNotes != null &&
                  data.paymentNotes!.trim().isNotEmpty) ...<pw.Widget>[
                pw.SizedBox(height: 12),
                pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: _surfaceBg,
                    border: pw.Border.all(color: _border),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(6),
                    ),
                  ),
                  child: pw.Text(
                    'Note : ${_safeText(data.paymentNotes!)}',
                    style: pw.TextStyle(color: _mutedText, fontSize: 9.5),
                  ),
                ),
              ],

              pw.SizedBox(height: 22),

              // Récapitulatif de situation financière
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: _surfaceBg,
                  border: pw.Border.all(color: _border),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: <pw.Widget>[
                    pw.Text(
                      'SITUATION DU FRAIS DE SCOLARITE',
                      style: pw.TextStyle(
                        color: _irisNavy,
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.7,
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    _summaryRow(
                      'Montant total facture',
                      _formatAmount(data.feeTotalAmountCents),
                    ),
                    pw.SizedBox(height: 6),
                    _summaryRow(
                      'Total deja paye (cumule)',
                      _formatAmount(data.feePaidAmountCents),
                      valueColor: _emerald,
                    ),
                    pw.Divider(color: _border, height: 16),
                    _summaryRow(
                      'Solde restant a payer',
                      _formatAmount(remainingCents),
                      bold: true,
                      valueColor: remainingCents == 0 ? _emerald : _irisNavy,
                    ),
                  ],
                ),
              ),

              pw.Spacer(),

              // Pied de page officiel
              pw.Divider(color: _border),
              pw.SizedBox(height: 6),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Text(
                    'Document genere par ScolaPay — Ecole IRIS',
                    style: pw.TextStyle(color: _mutedText, fontSize: 8.5),
                  ),
                  pw.Text(
                    'ID paiement : ${_safeText(data.receipt.paymentId)}',
                    style: pw.TextStyle(color: _mutedText, fontSize: 8.5),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _infoLine(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 2),
      child: pw.RichText(
        text: pw.TextSpan(
          children: <pw.InlineSpan>[
            pw.TextSpan(
              text: '$label : ',
              style: pw.TextStyle(
                color: _mutedText,
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.TextSpan(
              text: _safeText(value),
              style: pw.TextStyle(color: _slateText, fontSize: 9.5),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _tableHeader(String text, {bool alignRight = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: pw.Text(
        text,
        textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 9.5,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  static pw.Widget _tableCell(
    String text, {
    bool alignRight = false,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: pw.Text(
        text,
        textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          color: _slateText,
          fontSize: 10,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _summaryRow(
    String label,
    String value, {
    bool bold = false,
    PdfColor? valueColor,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        pw.Text(
          label,
          style: pw.TextStyle(
            color: bold ? _slateText : _mutedText,
            fontSize: bold ? 11 : 10,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            color: valueColor ?? _slateText,
            fontSize: bold ? 12 : 10.5,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }

  static String _formatDate(DateTime date) {
    return DateFormat('dd/MM/yyyy').format(date);
  }

  static String _formatAmount(int cents) {
    final double euros = cents / 100.0;
    final String formatted = NumberFormat('#,##0.00', 'fr_FR')
        .format(euros)
        .replaceAll('\u202F', ' ')
        .replaceAll('\u00A0', ' ');
    return '$formatted EUR';
  }

  /// Remplace les caractères hors Latin-1 (ex. tiret cadratin, apostrophe courbe,
  /// espace insécable fine) pour un rendu Helvetica PDF 100 % net.
  static String _safeText(String input) {
    return input
        .replaceAll('\u2014', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2019', "'")
        .replaceAll('\u2018', "'")
        .replaceAll('\u202F', ' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u20AC', 'EUR');
  }
}

import { PDFDocument, StandardFonts, rgb } from 'pdf-lib';
import { PaymentMethod } from './config';

export interface ReceiptPdfInput {
  receiptNumber: string;
  paymentId: string;
  paymentReference: string;
  studentFullName: string;
  studentNumber: string;
  studentProgram: string | null;
  feeLabel: string;
  academicYear: string;
  amountCents: number;
  feeTotalAmountCents: number;
  feePaidAfterCents: number;
  paidAt: Date;
  issuedAt: Date;
  method: PaymentMethod;
  recordedByName: string;
  installmentLabel?: string | null;
}

const METHOD_LABELS: Record<PaymentMethod, string> = {
  bank_transfer: 'Virement bancaire',
  card: 'Carte bancaire',
  cash: 'Espèces',
  check: 'Chèque',
  other: 'Autre',
};

function formatEuroCents(cents: number): string {
  const sign = cents < 0 ? '-' : '';
  const abs = Math.abs(cents);
  const euros = Math.floor(abs / 100);
  const remainder = abs % 100;
  const eurosGrouped = euros
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
  return `${sign}${eurosGrouped},${remainder.toString().padStart(2, '0')} EUR`;
}

function formatDateFr(date: Date): string {
  const dd = date.getUTCDate().toString().padStart(2, '0');
  const mm = (date.getUTCMonth() + 1).toString().padStart(2, '0');
  const yyyy = date.getUTCFullYear();
  return `${dd}/${mm}/${yyyy}`;
}

/**
 * pdf-lib StandardFonts (WinAnsi) : nettoie les caractères non-WinAnsi éventuels.
 */
function sanitizeWinAnsi(input: string): string {
  return input
    .replace(/\u202F|\u00A0/g, ' ')
    .replace(/[\u2018\u2019]/g, "'")
    .replace(/[\u201C\u201D]/g, '"')
    .replace(/[\u2013\u2014]/g, '-')
    .replace(/[^\x20-\xFF]/g, '?');
}

export async function generateReceiptPdfBytes(
  input: ReceiptPdfInput,
): Promise<Uint8Array> {
  const pdfDoc = await PDFDocument.create();
  pdfDoc.setTitle(`Reçu de paiement ${input.receiptNumber}`);
  pdfDoc.setAuthor('ScolaPay');
  pdfDoc.setSubject('Reçu officiel de frais de scolarité');

  const page = pdfDoc.addPage([595.28, 841.89]); // A4
  const fontRegular = await pdfDoc.embedFont(StandardFonts.Helvetica);
  const fontBold = await pdfDoc.embedFont(StandardFonts.HelveticaBold);

  const primary = rgb(0 / 255, 20 / 255, 52 / 255); // #001434 (École IRIS)
  const secondary = rgb(253 / 255, 197 / 255, 0 / 255); // #FDC500 (École IRIS)
  const success = rgb(38 / 255, 167 / 255, 105 / 255); // #26A769
  const successBg = rgb(220 / 255, 252 / 255, 231 / 255); // #DCFCE7
  const surfaceBg = rgb(245 / 255, 247 / 255, 250 / 255); // #F5F7FA
  const border = rgb(211 / 255, 222 / 255, 233 / 255);
  const textDark = rgb(16 / 255, 32 / 255, 51 / 255);
  const textMuted = rgb(82 / 255, 101 / 255, 122 / 255);
  const white = rgb(1, 1, 1);

  const margin = 48;
  const contentWidth = 595.28 - margin * 2;

  // En-tête bleu foncé
  page.drawRectangle({
    x: 0,
    y: 726,
    width: 595.28,
    height: 115.89,
    color: primary,
  });

  page.drawText('ScolaPay', {
    x: margin,
    y: 786,
    size: 26,
    font: fontBold,
    color: white,
  });

  page.drawText(sanitizeWinAnsi('REÇU OFFICIEL DE PAIEMENT DE SCOLARITÉ'), {
    x: margin,
    y: 758,
    size: 11,
    font: fontRegular,
    color: rgb(220 / 255, 232 / 255, 248 / 255),
  });

  // Numéro de reçu à droite
  const receiptLabel = sanitizeWinAnsi(`N° ${input.receiptNumber}`);
  const receiptWidth = fontBold.widthOfTextAtSize(receiptLabel, 13);
  page.drawText(receiptLabel, {
    x: 595.28 - margin - receiptWidth,
    y: 786,
    size: 13,
    font: fontBold,
    color: white,
  });

  const issuedLabel = sanitizeWinAnsi(`Émis le ${formatDateFr(input.issuedAt)}`);
  const issuedWidth = fontRegular.widthOfTextAtSize(issuedLabel, 10);
  page.drawText(issuedLabel, {
    x: 595.28 - margin - issuedWidth,
    y: 762,
    size: 10,
    font: fontRegular,
    color: rgb(220 / 255, 232 / 255, 248 / 255),
  });

  // Badge vert PAIEMENT VALIDÉ
  page.drawRectangle({
    x: margin,
    y: 672,
    width: 148,
    height: 28,
    color: successBg,
    borderColor: success,
    borderWidth: 1,
  });
  page.drawText(sanitizeWinAnsi('PAIEMENT VALIDÉ'), {
    x: margin + 18,
    y: 682,
    size: 10,
    font: fontBold,
    color: success,
  });

  // Carte Montant encaissé
  page.drawRectangle({
    x: margin,
    y: 576,
    width: contentWidth,
    height: 76,
    color: surfaceBg,
    borderColor: border,
    borderWidth: 1,
  });
  page.drawText(sanitizeWinAnsi('Montant réglé'), {
    x: margin + 20,
    y: 626,
    size: 11,
    font: fontRegular,
    color: textMuted,
  });
  page.drawText(sanitizeWinAnsi(formatEuroCents(input.amountCents)), {
    x: margin + 20,
    y: 594,
    size: 24,
    font: fontBold,
    color: success,
  });

  const remainingCents = Math.max(
    0,
    input.feeTotalAmountCents - input.feePaidAfterCents,
  );
  const remainingText = sanitizeWinAnsi(
    `Reste à payer sur ce frais : ${formatEuroCents(remainingCents)}`,
  );
  const remWidth = fontBold.widthOfTextAtSize(remainingText, 10);
  page.drawText(remainingText, {
    x: 595.28 - margin - 20 - remWidth,
    y: 604,
    size: 10,
    font: fontBold,
    color: primary,
  });

  // Tableau des informations détaillées
  const rows: Array<[string, string]> = [
    ['Étudiant', input.studentFullName],
    ['Numéro étudiant', input.studentNumber],
    ['Filière / Classe', input.studentProgram ?? 'Non renseignée'],
    ['Frais concerné', input.feeLabel],
    ...(input.installmentLabel
      ? ([['Échéance concernée', input.installmentLabel]] as Array<
          [string, string]
        >)
      : []),
    ['Année scolaire', input.academicYear],
    ['Date du paiement', formatDateFr(input.paidAt)],
    ['Mode de paiement', METHOD_LABELS[input.method]],
    ['Référence paiement', input.paymentReference],
    ['Montant total du frais', formatEuroCents(input.feeTotalAmountCents)],
    ['Total cumulé payé', formatEuroCents(input.feePaidAfterCents)],
    ['Reste à payer', formatEuroCents(remainingCents)],
    ['Enregistré par', input.recordedByName],
  ];

  let y = 538;
  page.drawText(sanitizeWinAnsi('Détails de la transaction'), {
    x: margin,
    y,
    size: 13,
    font: fontBold,
    color: primary,
  });
  y -= 16;

  page.drawLine({
    start: { x: margin, y },
    end: { x: 595.28 - margin, y },
    thickness: 1.5,
    color: secondary,
  });
  y -= 24;

  for (const [label, value] of rows) {
    page.drawText(sanitizeWinAnsi(label), {
      x: margin,
      y,
      size: 10.5,
      font: fontRegular,
      color: textMuted,
    });
    const sanitizedVal = sanitizeWinAnsi(value);
    const valWidth = fontBold.widthOfTextAtSize(sanitizedVal, 10.5);
    page.drawText(sanitizedVal, {
      x: 595.28 - margin - valWidth,
      y,
      size: 10.5,
      font: fontBold,
      color: textDark,
    });

    y -= 10;
    page.drawLine({
      start: { x: margin, y },
      end: { x: 595.28 - margin, y },
      thickness: 0.5,
      color: border,
    });
    y -= 20;
  }

  // Pied de page
  page.drawLine({
    start: { x: margin, y: 76 },
    end: { x: 595.28 - margin, y: 76 },
    thickness: 0.75,
    color: border,
  });
  page.drawText(
    sanitizeWinAnsi(
      `Identifiant technique : ${input.paymentId} — Document généré automatiquement par ScolaPay.`,
    ),
    {
      x: margin,
      y: 56,
      size: 8.5,
      font: fontRegular,
      color: textMuted,
    },
  );

  return pdfDoc.save();
}

/// The desk's two operating manuals as branded, printable PDFs.
///
/// The admin guide teaches a new staff member the procurement pipeline
/// end-to-end; the vendor guide is written FOR a supplier and explains
/// exactly — and only — what their own sheet expects of them. Both are
/// generated from the structured content below, so updating a workflow
/// means editing a list of strings, not a design file, and the guides
/// can never drift ahead of or behind what the buttons actually do
/// without the diff showing it.
///
/// The vendor guide deliberately says nothing about margins, other
/// suppliers, tiers, or the desk's internals: it goes OUTSIDE the
/// company.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'pdf_branding.dart';

const _navy = PdfColor.fromInt(0xFF102748);
const _blue = PdfColor.fromInt(0xFF004577);
const _accent = PdfColor.fromInt(0xFF1E78C8);
const _accentSoft = PdfColor.fromInt(0xFF8FC1F0);
const _paper = PdfColor.fromInt(0xFFF7FAFD);

class _Section {
  const _Section(this.title, this.paragraphs, {this.steps = const []});
  final String title;
  final List<String> paragraphs;
  final List<String> steps;
}

const _adminGuide = [
  _Section('What this desk is', [
    'Every customer request — hotel, transport, flight, group ticket — '
        'lands here with a reference like MF-REQ-20260812-0001. The desk '
        'distributes it to your suppliers, collects their quotations, '
        'lets you approve ONE with your margin applied, and publishes '
        'the selling price to the customer\'s tracker. The customer '
        'never sees a supplier\'s name, their cost, or your margin.',
  ]),
  _Section('The request lifecycle', [], steps: [
    'NEW — the form was submitted; the reference exists.',
    'SENT TO VENDORS — the fan-out wrote a row into each matching '
        'supplier\'s sheet (usually within seconds).',
    'QUOTATIONS RECEIVED — at least one supplier typed a rate; the '
        'server pull imports it automatically on the configured cadence.',
    'RATE SELECTED — you approved a quotation. Losing quotes are '
        'rejected automatically, the tracker shows the tentative '
        'selling price, and a vendor bill is posted to Finance.',
    'CONFIRMED / COMPLETED — booking confirmed and delivered.',
  ]),
  _Section('Reviewing quotations', [
    'Open a request card and press "View quotes". Each quotation shows '
        'the supplier\'s cost in small type and YOUR CUSTOMER\'S PRICE '
        'in large type — the margin rules (Margins button) decide the '
        'difference. Never read the small number to a customer.',
  ], steps: [
    'Approve — chooses this supplier, rejects the rest, publishes the '
        'selling rate to the tracker, posts the bill to Finance.',
    'Revise — sends the supplier your note and asks them to re-quote.',
    'Reject — declines this quotation only.',
    'Quotation PDF — a branded customer document with the selling '
        'price only; the WhatsApp button sends the same figure to the '
        'customer\'s own number.',
  ]),
  _Section('Suppliers and their sheets', [
    'Each supplier has ONE Google Sheet with a tab per service. '
        '"Create sheet" builds it already wired to the pipeline; for a '
        'supplier with an old-style sheet, paste its Sheet ID and press '
        '"Migrate to Gateway". "Sync tabs" repairs a sheet whose tabs '
        'or columns someone changed. Re-share and Revoke control who at '
        'the supplier can open it.',
    'Suppliers answer by typing into the quote columns and ticking '
        'Submit. Nothing else in their sheet is read.',
  ]),
  _Section('When something looks wrong', [], steps: [
    'A request shows "held" — its intake was incomplete or the '
        'pipeline is paused; the card says which and the Send button '
        'releases it.',
    'A request shows "no vendor matched" — no supplier is registered '
        'for that service. Add one under Vendor pipeline.',
    '"Delivery failed" — the sheet rejected the row; the card\'s error '
        'text says why. Fix and press Resend.',
    'Quotes are not arriving — press "Sync all vendor sheets" and '
        'check the Vendor pipeline test button (it verifies the '
        'Gateway\'s reachability AND its token).',
  ]),
  _Section('Rules that keep you safe', [], steps: [
    'No customer phone, email, or home city ever reaches a supplier '
        'sheet or WhatsApp — enforced by tests, not by memory.',
    'Approving is the only action that prices the customer; it always '
        'confirms what you chose and what it costs against the '
        'cheapest.',
    'Deleting a request removes its quotes, tracker entry and fan-out '
        'ledger together — only after confirmation, and only for '
        'admins with the delete permission.',
  ]),
];

const _vendorGuide = [
  _Section('Welcome', [
    'MavensFly Travel & Tours sends you availability requests in this '
        'Google Sheet. Each service you serve has its own tab. New '
        'requests appear as new rows — check the sheet when WhatsApp '
        'tells you a request has arrived, or a few times a day.',
  ]),
  _Section('Answering a request', [], steps: [
    'Find the new row — the Request ID, dates and requirements are '
        'filled in for you. Columns on the left are OURS: never edit '
        'them.',
    'Type your answer in the quote columns: Available (yes/no), Rate, '
        'Currency, Room/Details, Meal Plan, Valid Until, and Notes.',
    'Attach your rate sheet or a screenshot if useful: paste a link in '
        'the Attachment column, or use Insert > Image > "Insert image '
        'in cell" and we will file a copy automatically.',
    'Tick the Submit checkbox. Our system collects your quote within '
        'minutes — you never need to send it anywhere.',
  ]),
  _Section('Good quotes win bookings', [], steps: [
    'Quote the TOTAL rate for the stay or service requested, in the '
        'currency stated — write the currency, never assume.',
    'State what the rate includes (meals, transfers, taxes) in Notes.',
    'Give a real validity date — expired quotes cannot be approved.',
    'If you cannot serve the request, answer Available = no. A fast '
        '"no" keeps your response rating healthy; silence hurts it.',
  ]),
  _Section('Things to never do', [], steps: [
    'Never edit the request columns, the Request ID, or the START '
        'HERE tab — the system rewrites them and your changes are lost.',
    'Never add or rename tabs or columns; ask us instead.',
    'Never share this sheet onward. Access is personal to your '
        'agency; ask us to add or remove your staff.',
  ]),
  _Section('Questions', [
    'WhatsApp us any time: +92 325 7359610. Reference the Request ID '
        'and we will know exactly which row you mean.',
  ]),
];

Future<void> _printGuide(
    String title, String subtitle, List<_Section> sections) async {
  final logo = await mfLogoImage();
  final pdf = pw.Document();
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: (context) => pw.Column(children: [
        pw.Divider(color: _accent, thickness: 0.6),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('mavensflytravel.com  ·  WhatsApp +92 325 7359610',
                style: const pw.TextStyle(fontSize: 8)),
            pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(
                    fontSize: 8, color: PdfColors.grey700)),
          ],
        ),
      ]),
      build: (context) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            if (logo != null)
              pw.Image(logo, height: 44)
            else
              pw.Text('MAVENS FLY',
                  style: pw.TextStyle(
                      color: _navy,
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 2)),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(title.toUpperCase(),
                    style: pw.TextStyle(
                        color: _navy,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 2)),
                pw.SizedBox(height: 2),
                pw.Text(subtitle,
                    style:
                        const pw.TextStyle(color: _blue, fontSize: 9)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Container(
            height: 2.2,
            decoration: const pw.BoxDecoration(
                gradient:
                    pw.LinearGradient(colors: [_accent, _accentSoft]))),
        pw.SizedBox(height: 14),
        for (final s in sections) ...[
          pw.Text(s.title,
              style: pw.TextStyle(
                  color: _navy,
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          for (final p in s.paragraphs)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Text(p,
                  style: const pw.TextStyle(fontSize: 9.5, lineSpacing: 2)),
            ),
          if (s.steps.isNotEmpty)
            pw.Container(
              width: double.infinity,
              margin: const pw.EdgeInsets.only(bottom: 4),
              padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12, vertical: 8),
              decoration: pw.BoxDecoration(
                color: _paper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: _accentSoft, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final (i, step) in s.steps.indexed)
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 2),
                      child: pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Container(
                            width: 14,
                            height: 14,
                            alignment: pw.Alignment.center,
                            margin: const pw.EdgeInsets.only(
                                right: 6, top: 1),
                            decoration: pw.BoxDecoration(
                              color: _accent,
                              borderRadius: pw.BorderRadius.circular(7),
                            ),
                            child: pw.Text('${i + 1}',
                                style: const pw.TextStyle(
                                    color: PdfColors.white,
                                    fontSize: 7.5)),
                          ),
                          pw.Expanded(
                            child: pw.Text(step,
                                style: const pw.TextStyle(
                                    fontSize: 9.5, lineSpacing: 2)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          pw.SizedBox(height: 8),
        ],
      ],
    ),
  );
  await Printing.layoutPdf(onLayout: (_) => pdf.save(), name: title);
}

/// The staff manual: pipeline, lifecycle, review, troubleshooting.
Future<void> printAdminGuidebook() => _printGuide(
    'Procurement Desk Guide',
    'Staff manual — internal',
    _adminGuide);

/// The supplier manual: safe to send outside the company.
Future<void> printVendorGuidebook() => _printGuide(
    'Supplier Sheet Guide',
    'For MavensFly suppliers',
    _vendorGuide);

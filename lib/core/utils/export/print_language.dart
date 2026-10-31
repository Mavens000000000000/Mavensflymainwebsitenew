/// The universal pre-print language gate.
///
/// Owner order (2026-10-30): "Urdu/English ka button hona chahiye —
/// quotation ya kuch bhi print karne se pehle." Every PDF generation
/// action in the admin console asks through [showPrintLanguageDialog]
/// BEFORE building the document, so the system never silently stays
/// English-only.
///
/// [PrintLanguagePreference.last] remembers the choice for the session
/// (default English); the dialog pre-selects it so confirming is one tap.
///
/// Renderers that cannot be translated (internal costing, generic report
/// tables, operational manuals) pass `urduAvailable: false` with a
/// reason — the Urdu button then shows disabled WITH the reason, never
/// a fake Urdu document.
library;

import 'package:flutter/material.dart';

import '../../../features/admin/quotation/document/document_models.dart';

export '../../../features/admin/quotation/document/document_models.dart'
    show DocumentLanguage;

/// Session memory for the last print-language choice.
///
/// Static on purpose: every print flow in this app session shares one
/// "last used" language, so the desk picks once and confirms after.
abstract final class PrintLanguagePreference {
  static DocumentLanguage last = DocumentLanguage.english;

  static void remember(DocumentLanguage l) => last = l;
}

/// Asks for the print language BEFORE a PDF is generated.
///
/// Returns the chosen [DocumentLanguage], or null when the user
/// cancels (the caller must then NOT generate the PDF).
///
/// When [urduAvailable] is false, the Urdu option renders disabled with
/// [urduUnavailableReason] shown beneath it — the button is still
/// visible (the owner wants the choice in front of every print), but it
/// cannot produce a fake translation.
Future<DocumentLanguage?> showPrintLanguageDialog(
  BuildContext context, {
  bool urduAvailable = true,
  String? urduUnavailableReason,
}) async {
  var selected = PrintLanguagePreference.last;
  // A remembered Urdu choice must not pre-select a disabled option.
  if (!urduAvailable && selected == DocumentLanguage.urdu) {
    selected = DocumentLanguage.english;
  }

  final choice = await showDialog<DocumentLanguage>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Print language · پرنٹ کی زبان'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Choose the language for this document.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 14),
              _LanguageButton(
                label: 'English',
                selected: selected == DocumentLanguage.english,
                onTap: () =>
                    setState(() => selected = DocumentLanguage.english),
              ),
              const SizedBox(height: 8),
              _LanguageButton(
                label: 'اردو (Urdu)',
                selected: selected == DocumentLanguage.urdu,
                enabled: urduAvailable,
                onTap: () =>
                    setState(() => selected = DocumentLanguage.urdu),
              ),
              if (!urduAvailable && urduUnavailableReason != null) ...[
                const SizedBox(height: 8),
                Text(
                  urduUnavailableReason,
                  style: const TextStyle(
                      fontSize: 12, color: Colors.black54),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel · منسوخ کریں'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, selected),
            child: const Text('Print · پرنٹ کریں'),
          ),
        ],
      ),
    ),
  );

  if (choice != null) PrintLanguagePreference.remember(choice);
  return choice;
}

class _LanguageButton extends StatelessWidget {
  const _LanguageButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = selected
        ? scheme.primary
        : scheme.outline.withValues(alpha: 0.5);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: border, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: selected
                        ? scheme.primary
                        : scheme.onSurface,
                  ),
                ),
              ),
              if (selected)
                Icon(Icons.check_circle,
                    size: 20, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

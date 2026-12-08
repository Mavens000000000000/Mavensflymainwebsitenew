/// The questions a campaign asks — editable, at last.
///
/// ── WHAT THIS REPLACES ─────────────────────────────────────────────────
///
/// Nothing. That is the point. The form was `const` Dart in
/// `campaign_form_spec.dart`: one spec per service, identical on every
/// campaign selling that service, changeable only by a deploy. The
/// campaign editor already offered around sixty controls — copy,
/// colours, dates, tiers, FAQ, SEO — and not one of them was a question
/// on the form. Marketing could rewrite the headline above the form and
/// not a single word inside it.
///
/// ── WHY THE DEFAULT IS "UNTOUCHED" AND NOT "A COPY" ────────────────────
///
/// A campaign starts with `form == null`, meaning "use the built-in spec
/// for this service". It stays that way until somebody actually changes
/// something here, and only then is the whole spec written to the
/// document.
///
/// The alternative — stamp a copy onto every campaign at creation —
/// looks tidier and is worse: every campaign ever made would be frozen
/// against the constants as they stood that day, and improving a
/// question centrally would reach none of them. Tracking the default
/// until someone deliberately departs from it is what keeps a fix to
/// the Umrah form arriving on the Umrah campaigns nobody has edited.
///
/// And once they HAVE departed, the campaign stops tracking, also
/// deliberately: an admin who reworded a question does not want a later
/// deploy quietly rewording it back.
///
/// ── WHAT IT REFUSES TO LET YOU DO ──────────────────────────────────────
///
/// Rename a field's KEY. The label is display copy and free to change;
/// the key is a contract. `vendor-row.js` reads answers by key —
/// `pick(d, "roomType")`, `num(d.makkahNights)` — and the CI guard
/// `check_campaign_fields.mjs` asserts every key resolves. A key typed
/// in this dialog cannot be checked by that guard, because the guard
/// reads source and this value lives in Firestore. So keys are chosen
/// from the ones the service's vendor row can actually read, and the
/// only way to add a new one is to add it in code where the guard can
/// see it.
///
/// Delete a contact field. A lead with no way to reach it is not a lead.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../marketing/campaign_form_spec.dart';
import 'widgets/console_components.dart';

/// Editable form state for one campaign. Owned by the campaign editor,
/// so Save writes the questions in the same document write as the copy.
class CampaignFormPanel extends StatefulWidget {
  const CampaignFormPanel({
    super.key,
    required this.serviceKey,
    required this.initial,
    required this.onChanged,
  });

  /// Which service the campaign sells. Decides the built-in spec this
  /// panel starts from, and which keys are offerable.
  final String serviceKey;

  /// The campaign's saved form, or null while it still tracks the
  /// built-in spec.
  final MarketingFormSpec? initial;

  /// Null means "back to tracking the default".
  final ValueChanged<MarketingFormSpec?> onChanged;

  @override
  State<CampaignFormPanel> createState() => _CampaignFormPanelState();
}

class _CampaignFormPanelState extends State<CampaignFormPanel> {
  MarketingFormSpec? _custom;

  @override
  void initState() {
    super.initState();
    _custom = widget.initial;
  }

  @override
  void didUpdateWidget(CampaignFormPanel old) {
    super.didUpdateWidget(old);
    // Changing the service changes what a supplier is asked to quote,
    // so the previous service's questions must not survive it — that is
    // how a hotel campaign came to ask for a cabin class. Dropping back
    // to the default is the honest reset.
    if (old.serviceKey != widget.serviceKey && _custom != null) {
      setState(() => _custom = null);
      widget.onChanged(null);
    }
  }

  /// The spec on screen: the campaign's own, or the service's built-in.
  MarketingFormSpec? get _spec =>
      campaignForm(_custom, widget.serviceKey);

  bool get _isCustom => _custom != null;

  /// Any edit promotes the built-in spec to this campaign's own copy.
  void _edit(List<FormFieldSpec> fields) {
    final base = _spec;
    if (base == null) return;
    final next = MarketingFormSpec(
      serviceKey: base.serviceKey,
      serviceLabel: base.serviceLabel,
      submitLabel: base.submitLabel,
      fields: fields,
    );
    setState(() => _custom = next);
    widget.onChanged(next);
  }

  void _reset() {
    setState(() => _custom = null);
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    if (spec == null) {
      return _Note(
        'This service has no form. Its landing page offers WhatsApp '
        'instead, which is honest but converts a fraction as well. '
        'Adding one is an entry in kMarketingForms — in code, where the '
        'build can check that every question reaches a supplier.',
        tone: cc.warning,
      );
    }
    final fields = spec.fields;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text('The questions this page asks',
              style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(width: 8),
          if (_isCustom)
            const StatusChip.followUp('Edited for this campaign')
          else
            const StatusChip.draft('Default for this service'),
          const Spacer(),
          if (_isCustom)
            TextButton(
              onPressed: _reset,
              child: const Text('Back to the default'),
            ),
        ]),
        const SizedBox(height: 2),
        Text(
          _isCustom
              ? 'This campaign keeps its own questions. A later change '
                  'to the standard ${spec.serviceLabel.toLowerCase()} '
                  'form will not reach it.'
              : 'Editing anything here gives this campaign its own copy. '
                  'Until then it follows the standard '
                  '${spec.serviceLabel.toLowerCase()} form.',
          style: AppType.bodySmall(color: cc.ink500),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < fields.length; i++)
          _FieldRow(
            key: ValueKey('${fields[i].key}/$i'),
            field: fields[i],
            index: i,
            total: fields.length,
            // Only earlier fields, and only ones with fixed choices: a
            // condition on a later answer can never be true when the
            // question is reached, and a condition on free text is a
            // string-match nobody can predict.
            conditionSources: [
              for (var j = 0; j < i; j++)
                if (fields[j].kind == FieldKind.choice) fields[j],
            ],
            onUp: i == 0 ? null : () => _edit(_moved(fields, i, i - 1)),
            onDown: i == fields.length - 1
                ? null
                : () => _edit(_moved(fields, i, i + 1)),
            onRemove: () =>
                _edit([...fields]..removeAt(i)),
            onChanged: (f) => _edit([...fields]..[i] = f),
          ),
        const SizedBox(height: 6),
        _AddField(
          spec: spec,
          onAdd: (f) => _edit([...fields, f]),
        ),
        const SizedBox(height: 6),
        _Note(
          'Name, WhatsApp number and email are always asked, always '
          'last, and are not listed here. A visitor from an ad will '
          'describe what they want before handing over a number, and a '
          'form that demands the number first loses the ones who were '
          'still deciding.',
        ),
      ],
    );
  }
}

List<FormFieldSpec> _moved(List<FormFieldSpec> fields, int from, int to) {
  final out = [...fields];
  out.insert(to, out.removeAt(from));
  return out;
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    super.key,
    required this.field,
    required this.index,
    required this.total,
    required this.conditionSources,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
    required this.onChanged,
  });

  final FormFieldSpec field;
  final int index;
  final int total;
  final List<FormFieldSpec> conditionSources;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onRemove;
  final ValueChanged<FormFieldSpec> onChanged;

  @override
  Widget build(BuildContext context) {
    final cond = field.showIf;
    final questionField = TextFormField(
      initialValue: field.label,
      decoration:
          const InputDecoration(labelText: 'Question', isDense: true),
      onChanged: (v) => onChanged(field.copyWith(label: v)),
    );
    final hintField = TextFormField(
      initialValue: field.hint,
      decoration: const InputDecoration(
          labelText: 'Example answer', isDense: true),
      onChanged: (v) => onChanged(field.copyWith(hint: v)),
    );
    // The key is shown, never edited — it is the contract the
    // vendor row reads by, and a typo here is a supplier column
    // that silently stays blank.
    final keyLabel = Tooltip(
      message: 'The field the supplier sheet reads. Fixed — a '
          'renamed key is a blank column on the vendor row.',
      child: Text(field.key, style: AppType.labelSmall()),
    );
    final requiredToggle = Tooltip(
      message: 'Must be answered before the form can be sent',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Checkbox(
          value: field.required,
          visualDensity: VisualDensity.compact,
          onChanged: (v) =>
              onChanged(field.copyWith(required: v ?? false)),
        ),
        Text('Required', style: AppType.bodySmall()),
      ]),
    );
    final rowActions = <Widget>[
      IconButton(
        tooltip: 'Move up',
        icon: const Icon(Icons.arrow_upward, size: 16),
        onPressed: onUp,
      ),
      IconButton(
        tooltip: 'Move down',
        icon: const Icon(Icons.arrow_downward, size: 16),
        onPressed: onDown,
      ),
      IconButton(
        tooltip: 'Remove this question',
        icon: const Icon(Icons.close, size: 16),
        onPressed: onRemove,
      ),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      decoration: BoxDecoration(
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // One row on desktop; on a phone the two fields keep the
          // top line and the key/required/move controls drop to a
          // second line instead of crushing the fields to slivers
          // (the campaign dialog is ~342px wide there).
          LayoutBuilder(builder: (context, box) {
            if (box.maxWidth >= 560) {
              return Row(children: [
                Expanded(flex: 3, child: questionField),
                const SizedBox(width: 6),
                Expanded(flex: 2, child: hintField),
                const SizedBox(width: 6),
                keyLabel,
                const SizedBox(width: 4),
                requiredToggle,
                ...rowActions,
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(flex: 3, child: questionField),
                  const SizedBox(width: 6),
                  Expanded(flex: 2, child: hintField),
                ]),
                const SizedBox(height: 2),
                Row(children: [
                  keyLabel,
                  const SizedBox(width: 4),
                  requiredToggle,
                  const Spacer(),
                  ...rowActions,
                ]),
              ],
            );
          }),
          if (conditionSources.isNotEmpty)
            Row(children: [
              Text('Only ask when', style: AppType.bodySmall()),
              const SizedBox(width: 6),
              DropdownButton<String>(
                value: cond?.field ?? '',
                isDense: true,
                items: [
                  const DropdownMenuItem(value: '', child: Text('always')),
                  for (final s in conditionSources)
                    DropdownMenuItem(value: s.key, child: Text(s.label)),
                ],
                onChanged: (v) {
                  if (v == null || v.isEmpty) {
                    onChanged(field.copyWith(clearShowIf: true));
                    return;
                  }
                  final src =
                      conditionSources.firstWhere((s) => s.key == v);
                  onChanged(field.copyWith(
                      showIf: FieldCondition(v, [src.choices.first])));
                },
              ),
              if (cond != null) ...[
                const SizedBox(width: 6),
                Text('is', style: AppType.bodySmall()),
                const SizedBox(width: 6),
                DropdownButton<String>(
                  value: cond.equalsAny.first,
                  isDense: true,
                  items: [
                    for (final c in conditionSources
                        .firstWhere((s) => s.key == cond.field,
                            orElse: () => field)
                        .choices)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => v == null
                      ? null
                      : onChanged(field.copyWith(
                          showIf: FieldCondition(cond.field, [v]))),
                ),
              ],
            ]),
        ],
      ),
    );
  }
}

/// Adding a question back after removing it.
///
/// Only offers keys from the service's built-in spec, and only ones not
/// already on the form. That is the whole safety property: every key
/// this can produce is one `check_campaign_fields.mjs` has already
/// verified reaches a supplier. A free-text key box would let somebody
/// invent `roomtype` and get a blank column with no error anywhere.
class _AddField extends StatelessWidget {
  const _AddField({required this.spec, required this.onAdd});

  final MarketingFormSpec spec;
  final ValueChanged<FormFieldSpec> onAdd;

  @override
  Widget build(BuildContext context) {
    final present = {for (final f in spec.fields) f.key};
    final available = [
      for (final f in marketingFormFor(spec.serviceKey)?.fields ??
          const <FormFieldSpec>[])
        if (!present.contains(f.key)) f,
    ];
    if (available.isEmpty) {
      return _Note('Every question this service can ask is on the form.');
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Add back:', style: AppType.bodySmall()),
        ),
        for (final f in available)
          // An outlined button, not a bare ActionChip: adding a
          // question is an action, and it now wears the console's
          // action grammar (same corner and height as the toolbar
          // buttons) instead of Material's default chip.
          OutlinedButton.icon(
            icon: const Icon(Icons.add, size: 14),
            label: Text(f.label),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.smd),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
            // The condition is deliberately dropped: it referenced a
            // field that may no longer be above this one, and a
            // condition pointing at a question that is not asked hides
            // this one for ever.
            onPressed: () => onAdd(f.copyWith(clearShowIf: true)),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.tone});
  final String text;
  final Color? tone;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(text,
            style: AppType.bodySmall(color: tone ?? cc.ink500)),
      );
}

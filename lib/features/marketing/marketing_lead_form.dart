/// The public form on a marketing landing page, built from a spec.
///
/// ── WHY A RENDERER AND NOT ANOTHER HAND-BUILT FORM ─────────────────────
///
/// There is one form on campaign pages today — the flight itinerary form
/// — and it is shown whatever the campaign sells. Hand-building a second
/// one for hotels and a third for Umrah would give three forms to keep
/// in step, and the fourth service would get whichever was nearest.
///
/// This renders `MarketingFormSpec`. Adding visas or tours is an entry
/// in `kMarketingForms`, not a screen.
///
/// ── MOBILE FIRST, LITERALLY ────────────────────────────────────────────
///
/// Meta traffic is overwhelmingly phone traffic, and this form is the
/// only thing on the page that matters. So: one column under 640px,
/// 48-logical-pixel touch targets, the numeric keyboard on numeric
/// fields, a native date picker rather than a typed string, and no
/// animation on the critical path.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/marketing/attribution.dart';
import '../../core/widgets/external_links.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/repositories.dart';
import '../../data/models/inquiry.dart';
import '../../data/submit_request.dart';
import 'campaign_form_spec.dart';
import 'campaign_submission.dart';

/// The tracking key: the last nine digits of the number, exactly as the
/// hotel, flight and service forms store it and `functions/track.js`
/// looks it up.
String _trackingPhoneKey(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.length > 9 ? digits.substring(digits.length - 9) : digits;
}

class MarketingLeadForm extends ConsumerStatefulWidget {
  const MarketingLeadForm({
    super.key,
    required this.spec,
    this.campaignSlug = '',
    this.campaignName = '',
    this.title = '',
    this.subtitle = '',
    this.accent,
    this.onSubmitted,
  });

  final MarketingFormSpec spec;

  /// The `marketingPages` doc id. The backend forks vendor routing on
  /// it, so an empty value means "no campaign routing" — which routes
  /// to nobody by design.
  final String campaignSlug;

  /// The human campaign label. The ONLY campaign string that may be put
  /// in front of a vendor (see `vendorSafe`).
  final String campaignName;

  final String title;
  final String subtitle;
  final Color? accent;
  final void Function(String requestNumber)? onSubmitted;

  @override
  ConsumerState<MarketingLeadForm> createState() =>
      _MarketingLeadFormState();
}

class _MarketingLeadFormState extends ConsumerState<MarketingLeadForm> {
  final _formKey = GlobalKey<FormState>();
  final _answers = <String, String>{};
  final _controllers = <String, TextEditingController>{};
  bool _submitting = false;
  String? _number;
  String _error = '';

  @override
  void initState() {
    super.initState();
    // The counter document is fetched now so the submit path does not
    // pay for a cold read. Fire and forget.
    prewarmRequestCounter();
    for (final f in widget.spec.allFields) {
      if (f.kind == FieldKind.choice) {
        _answers[f.key] = f.choices.isEmpty ? '' : f.choices.first;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(String key) =>
      _controllers.putIfAbsent(key, TextEditingController.new);

  Color get _accent => widget.accent ?? AppColors.gold700;

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      // Pruned ONCE, and both halves below read the same map: an answer
      // given and then hidden by a later change of mind — a return date
      // typed before switching to One Way — must not travel to a
      // supplier, and it used to reach the desk and the Central Leads
      // register anyway because the base document read the unpruned
      // answers three lines further down.
      final answers = widget.spec.prune(_answers);
      final composed = composeMarketingSubmission(
        spec: widget.spec,
        answers: answers,
        campaignSlug: widget.campaignSlug,
        campaignName: widget.campaignName,
        attribution: currentAttribution(),
      );
      final outcome = await submitProcurementRequest(
        requestDoc: (number) => {
          // The base document, then the composed fields on top. The
          // composer decides dept / source / campaign / typed dates,
          // so anything HotelRequest defaults is overwritten by a real
          // answer or removed by its absence.
          //
          // The two dates are required by the constructor and stripped
          // straight back out by withoutDefaultedFacts — a sentinel
          // here can never reach the document, and only the composer's
          // real answers do.
          ...withoutDefaultedFacts(HotelRequest(
            service: widget.spec.serviceKey,
            number: number,
            customerName: answers['name'] ?? '',
            phone: answers['phone'] ?? '',
            email: answers['email'] ?? '',
            city: answers['city'] ?? '',
            checkIn: DateTime(2000),
            checkOut: DateTime(2000),
          ).toMap()),
          ...composed.requestFields,
          'number': number,
          'requestRef': number,
        },
        statusMirror: (number) => {
          'status': 'received',
          'hotel': '',
          'city': composed.summary,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
          // The last NINE digits — what every other public form stores and
          // what the server's phone lookup queries. This used
          // Party.normalisePhone, which keeps the last TEN, so no campaign
          // customer could ever track their request by phone.
          'phoneKey': _trackingPhoneKey(_answers['phone'] ?? ''),
        },
        // NOT optional here. The CRM half being a callback the caller
        // could forget is exactly why a public hotel enquiry has never
        // appeared in Leads & CRM.
        deferred: (number) => ref
            .read(customerActionsProvider)
            .submitInquiry(Inquiry(
              requestRef: number,
              name: _answers['name'] ?? '',
              phone: _answers['phone'] ?? '',
              email: _answers['email'] ?? '',
              city: _answers['city'] ?? '',
              service: composed.leadService,
              dept: composed.leadDept,
              campaign: widget.campaignName,
              source: composed.leadSource,
              // The routing key, on the document Leads & CRM actually
              // reads. The campaign's configured department and its
              // "assign this to me" both hang off `campaignRouting/
              // {slug}`, which the fan-out can only look up if the lead
              // carries the slug — and only the procurement request
              // did. So the admin set a department, the panel said
              // "applied server-side", and on the half anyone opened
              // the lead kept whatever the service implied.
              campaignId: widget.campaignSlug,
              // The answers, keyed as they were asked. The lead dialog
              // has rendered `formAnswers` since it was written and no
              // path had ever written it, so every campaign lead's
              // detail view was one flattened sentence.
              formAnswers: composed.formAnswers,
              attribution: composed.attributionMap,
              message: (_answers['notes'] ?? '').isEmpty
                  ? composed.summary
                  : '${composed.summary} — ${_answers['notes']}',
            )),
      );
      if (!mounted) return;
      setState(() {
        _number = outcome.number;
        _submitting = false;
      });
      widget.onSubmitted?.call(outcome.number);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        // Named, never swallowed. A form that fails silently is a lead
        // the customer thinks they sent.
        _error = 'We could not send that just now. Please try again, '
            'or message us on WhatsApp — nothing was lost.';
      });
      debugPrint('marketing form submit failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_number != null) return _submitted(context);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.title.isNotEmpty)
            Text(widget.title, style: AppType.h2().copyWith(fontSize: 22)),
          if (widget.subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(widget.subtitle, style: AppType.bodySmall()),
          ],
          const SizedBox(height: AppSpace.md),
          // visibleFields, not allFields: a question whose premise has
          // not been established is not asked. A One Way trip does not
          // get a Return date box — and an empty Return date on the
          // vendor row is indistinguishable from one the customer
          // forgot, so the supplier quotes a leg nobody wanted or
          // writes back to ask.
          for (final f in widget.spec.visibleFields(_answers)) ...[
            _field(f),
            const SizedBox(height: AppSpace.smd),
          ],
          if (_error.isNotEmpty) ...[
            Text(_error,
                style: AppType.bodySmall(color: AppColors.error)),
            const SizedBox(height: AppSpace.sm),
          ],
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(_submitting
                  ? 'Sending…'
                  : widget.spec.submitLabel),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'We reply on WhatsApp. Your details are never shared with '
            'anyone outside MavensFly.',
            textAlign: TextAlign.center,
            style: AppType.bodySmall(color: AppColors.textTertiary)
                .copyWith(fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _field(FormFieldSpec f) {
    switch (f.kind) {
      case FieldKind.choice:
        return DropdownButtonFormField<String>(
          initialValue: _answers[f.key],
          decoration: _dec(f),
          // isExpanded, or a long option overflows the field instead of
          // ellipsising. Caught at 390px — the width most of this
          // traffic actually arrives on — by a choice reading "GMC /
          // SUV (up to 6)". A dropdown that paints a yellow-and-black
          // overflow stripe across an ad landing page costs the lead.
          isExpanded: true,
          items: [
            for (final c in f.choices)
              DropdownMenuItem(
                value: c,
                child: Text(c, overflow: TextOverflow.ellipsis),
              ),
          ],
          // setState, because a choice is what other fields depend on.
          // Without it, switching to Round Trip left the Return date
          // hidden until something else happened to rebuild.
          onChanged: (v) => setState(() => _answers[f.key] = v ?? ''),
        );
      case FieldKind.date:
        return _DateField(
          spec: f,
          value: _answers[f.key] ?? '',
          decoration: _dec(f),
          onPicked: (iso) => setState(() => _answers[f.key] = iso),
        );
      case FieldKind.integer:
        return TextFormField(
          controller: _ctrl(f.key),
          decoration: _dec(f),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          validator: (v) => _validateInt(f, v),
          onChanged: (v) => _answers[f.key] = v,
        );
      case FieldKind.phone:
        return TextFormField(
          controller: _ctrl(f.key),
          decoration: _dec(f),
          keyboardType: TextInputType.phone,
          validator: (v) {
            final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
            if (digits.length < 10) {
              return 'Enter a valid mobile number so we can send your '
                  'quotation.';
            }
            return null;
          },
          onChanged: (v) => _answers[f.key] = v,
        );
      case FieldKind.email:
        return TextFormField(
          controller: _ctrl(f.key),
          decoration: _dec(f),
          keyboardType: TextInputType.emailAddress,
          validator: (v) {
            final s = (v ?? '').trim();
            if (s.isEmpty) return null; // optional everywhere
            if (!s.contains('@') || !s.contains('.')) {
              return 'That email address looks incomplete.';
            }
            return null;
          },
          onChanged: (v) => _answers[f.key] = v,
        );
      case FieldKind.longText:
        return TextFormField(
          controller: _ctrl(f.key),
          decoration: _dec(f),
          minLines: 2,
          maxLines: 4,
          onChanged: (v) => _answers[f.key] = v,
        );
      case FieldKind.text:
        return TextFormField(
          controller: _ctrl(f.key),
          decoration: _dec(f),
          textCapitalization: TextCapitalization.words,
          validator: (v) => f.required && (v ?? '').trim().isEmpty
              ? 'Required'
              : null,
          onChanged: (v) => _answers[f.key] = v,
        );
    }
  }

  String? _validateInt(FormFieldSpec f, String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return f.required ? 'Required' : null;
    final n = int.tryParse(s);
    if (n == null) return 'Numbers only';
    if (n < f.min) return 'At least ${f.min}';
    if (n > f.max) return 'At most ${f.max}';
    return null;
  }

  InputDecoration _dec(FormFieldSpec f) => InputDecoration(
        labelText: f.required ? '${f.label} *' : f.label,
        hintText: f.hint.isEmpty ? null : f.hint,
        helperText: f.help.isEmpty ? null : f.help,
        helperMaxLines: 2,
        filled: true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 14, vertical: 16),
      );

  Widget _submitted(BuildContext context) {
    final n = _number ?? '';
    return Column(children: [
      Icon(Icons.check_circle, color: AppColors.success, size: 42),
      const SizedBox(height: 10),
      Text('Your request has been received.',
          textAlign: TextAlign.center,
          style: AppType.h3().copyWith(fontSize: 18)),
      const SizedBox(height: 12),
      Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: _accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: _accent.withValues(alpha: 0.45)),
        ),
        child: Column(children: [
          Text('REQUEST NUMBER',
              style: AppType.eyebrow(color: AppColors.textTertiary)
                  .copyWith(fontSize: 10, letterSpacing: 1.6)),
          const SizedBox(height: 4),
          // Semantics because SelectableText publishes nothing to the
          // accessibility tree on Flutter web, and this is the one
          // string the customer most needs to keep.
          Semantics(
            label: 'Request number $n',
            child: SelectableText(n,
                style: AppType.h3(color: _accent)
                    .copyWith(fontSize: 19, letterSpacing: 0.5)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Text(
        'Our ${widget.spec.serviceLabel.toLowerCase()} team is working '
        'on it now. You will hear from us on WhatsApp, usually within '
        '3–4 hours during working hours.',
        textAlign: TextAlign.center,
        style: AppType.bodySmall(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpace.md),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: n));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Request number copied.')));
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy number'),
          ),
          OutlinedButton.icon(
            onPressed: () => context.go('/track'),
            icon: const Icon(Icons.travel_explore_outlined, size: 16),
            label: const Text('Track request'),
          ),
          OutlinedButton.icon(
            onPressed: () => openWhatsApp(
                service: widget.spec.serviceKey,
                message: 'Assalam o Alaikum! My request number is $n.'),
            icon: const Icon(Icons.chat, size: 16),
            label: const Text('WhatsApp us'),
          ),
        ],
      ),
    ]);
  }
}

/// A tap-to-pick date. Never a typed string.
///
/// A date the visitor types as "15 Sept" parses as nothing, and the
/// composer drops it — so the desk sees no date and every SLA and
/// reminder view goes blind to the request while the raw text still
/// rides to the vendor. On a phone a picker is also simply faster.
class _DateField extends StatelessWidget {
  const _DateField({
    required this.spec,
    required this.value,
    required this.decoration,
    required this.onPicked,
  });

  final FormFieldSpec spec;
  final String value;
  final InputDecoration decoration;
  final void Function(String iso) onPicked;

  @override
  Widget build(BuildContext context) {
    final parsed = DateTime.tryParse(value);
    return FormField<String>(
      initialValue: value,
      validator: (_) =>
          spec.required && parsed == null ? 'Pick a date' : null,
      builder: (state) => InkWell(
        onTap: () async {
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: parsed ?? now.add(const Duration(days: 14)),
            firstDate: now.subtract(const Duration(days: 1)),
            lastDate: now.add(const Duration(days: 730)),
          );
          if (picked == null) return;
          final iso = picked.toIso8601String().split('T').first;
          state.didChange(iso);
          onPicked(iso);
        },
        child: InputDecorator(
          decoration: decoration.copyWith(
            errorText: state.errorText,
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
          ),
          child: Text(
            parsed == null ? 'Tap to choose' : value,
            style: parsed == null
                ? AppType.body(color: AppColors.textTertiary)
                : AppType.body(),
          ),
        ),
      ),
    );
  }
}

/// The base document minus the facts HotelRequest defaults when nobody
/// gave them — 2 adults, 1 room, 1 Jan 2000 for both dates.
///
/// The composer writes the typed dates and counts the form actually
/// asked, and a key it did not write must stay ABSENT, so the desk's
/// `hasPax` / `hasCheckOut` read false and the summary drops the
/// segment. With the defaults underneath, a visa lead for six people
/// rendered as "2 applicants" and every non-hotel lead printed a
/// check-out of 1 Jan 2000.
Map<String, dynamic> withoutDefaultedFacts(Map<String, dynamic> base) => {
      for (final e in base.entries)
        if (!const {'rooms', 'adults', 'children', 'checkIn', 'checkOut'}
            .contains(e.key))
          e.key: e.value,
    };

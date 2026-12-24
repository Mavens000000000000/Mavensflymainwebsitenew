/// Redesign Batch B2 — the shared components the spec (§3) names that
/// did not exist yet: the spec-exact status chip, the segmented
/// filter, and the money field with its one parser.
///
/// Everything here paints through `cc` (console_palette.dart), so
/// both brightnesses come from the same code path as the rest of the
/// console. B3–B6 adopted these across the console (135 call sites
/// in 29 files at the 2026-12-07 dashboard audit); the header's old
/// "not wired into a screen yet" note was stale and is gone.
library;

import '../../../core/utils/format.dart';
import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import 'admin_ui.dart';

// ── StatusChip ────────────────────────────────────────────────────────
//
// The redesign spec's chip: a dot plus the label, on the five exact
// (foreground, background) pairs of spec §1/§3. It renders THROUGH
// StatusPill — one pill implementation for the whole console — and
// differs from it only in naming the pairs instead of deriving a
// tint from a single colour. Existing StatusPill call sites are
// untouched.

enum _ChipKind { draft, sent, confirmed, followUp, cancelled, custom }

/// Dot + label status chip in the redesign spec's five states.
class StatusChip extends StatelessWidget {
  const StatusChip.draft(this.text, {super.key})
      : _kind = _ChipKind.draft,
        foreground = null,
        background = null;

  const StatusChip.sent(this.text, {super.key})
      : _kind = _ChipKind.sent,
        foreground = null,
        background = null;

  const StatusChip.confirmed(this.text, {super.key})
      : _kind = _ChipKind.confirmed,
        foreground = null,
        background = null;

  const StatusChip.followUp(this.text, {super.key})
      : _kind = _ChipKind.followUp,
        foreground = null,
        background = null;

  const StatusChip.cancelled(this.text, {super.key})
      : _kind = _ChipKind.cancelled,
        foreground = null,
        background = null;

  /// Any other state, with its pair named explicitly.
  const StatusChip.custom(this.text,
      {super.key, required this.foreground, required this.background})
      : _kind = _ChipKind.custom;

  final String text;
  final _ChipKind _kind;
  final Color? foreground;
  final Color? background;

  /// The spec pairs, resolved against the current brightness. The
  /// three status colours take StatusPill's 9% tint for their ground
  /// (the palette has no successBg-style tokens, and the tint is what
  /// every other pill in the console already sits on); Draft and Sent
  /// name real tokens. Every pair measures at least 4.7:1 in light
  /// and 6.0:1 in dark.
  (Color, Color) get _pair => switch (_kind) {
        _ChipKind.draft => (cc.textSecondary, cc.ink50),
        _ChipKind.sent => (cc.gold600, cc.gold100),
        _ChipKind.confirmed =>
          (cc.success, cc.success.withValues(alpha: .09)),
        _ChipKind.followUp =>
          (cc.warning, cc.warning.withValues(alpha: .09)),
        _ChipKind.cancelled =>
          (cc.error, cc.error.withValues(alpha: .09)),
        _ChipKind.custom => (foreground!, background!),
      };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _pair;
    return StatusPill(text, fg, showDot: true, backgroundColor: bg);
  }
}

// ── SegmentedFilter ───────────────────────────────────────────────────
//
// The pill group that replaces status dropdowns on list screens
// (spec §3): a mist track, the active option a raised surface pill,
// counts in tertiary text. Index-based on purpose — the screens that
// adopt it already hold a selected index or an enum they can map to
// one, and a generic over their value types would buy nothing.

/// One option in a [SegmentedFilter].
class SegmentedOption {
  const SegmentedOption(this.label, {this.count, this.icon});

  final String label;

  /// Shown after the label in tertiary text when set ("Drafts 202").
  final int? count;

  /// A 16 px icon 6 px before the label, coloured like the label
  /// (the operations boards' Board / List / Calendar). Null, the
  /// default, draws the label alone, as every filter always has.
  final IconData? icon;
}

/// Pill-group filter: mist track, active = surface pill + shadow.
class SegmentedFilter extends StatelessWidget {
  const SegmentedFilter({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.compact = false,
  });

  final List<SegmentedOption> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Every option on screen at once, for a few options that must all
  /// show on a phone (the hotel board's four lists at 358 px wide).
  /// The segments fill the track in proportion to their label length
  /// (label plus count, in characters) with 8 px side padding instead
  /// of 16, and each label sits in a [FittedBox] that shrinks it a
  /// little rather than wrapping, cutting or scrolling it away. Needs
  /// a bounded width. Off by default: every other filter keeps its
  /// track that scrolls sideways.
  final bool compact;

  /// A segment's share of a compact track: its label and count, in
  /// characters, as they are drawn ("Arrivals  12" is 12).
  static int _share(SegmentedOption o) {
    final n =
        o.label.length + (o.count == null ? 0 : 2 + '${o.count}'.length);
    return n < 1 ? 1 : n;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      // A filter with six long labels on a 390px phone scrolls
      // sideways inside its own track rather than clipping the last
      // option off the screen. A compact one shares the track out
      // instead (see [compact]).
      child: compact
          ? Row(
              children: [
                for (var i = 0; i < options.length; i++)
                  Expanded(flex: _share(options[i]), child: _pill(i)),
              ],
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < options.length; i++) _pill(i),
                ],
              ),
            ),
    );
  }

  Widget _pill(int i) {
    final option = options[i];
    final selected = i == selectedIndex;
    final labelStyle = AppType.bodySmall(
      color: selected ? cc.textPrimary : cc.textSecondary,
    ).copyWith(
      fontSize: 13,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
    );
    final Widget text = Text.rich(
      TextSpan(children: [
        TextSpan(text: option.label, style: labelStyle),
        if (option.count != null)
          TextSpan(
            text: '  ${option.count}',
            style: labelStyle.copyWith(
                color: cc.textTertiary, fontWeight: FontWeight.w600),
          ),
      ]),
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    Widget content = option.icon == null
        ? text
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(option.icon, size: 16, color: labelStyle.color),
              const SizedBox(width: AppSpace.xs2),
              text,
            ],
          );
    if (compact) {
      // Shrinks the label a little in a tight segment; never wraps it.
      content = FittedBox(fit: BoxFit.scaleDown, child: content);
    }
    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: selected ? null : () => onChanged(i),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: AnimatedContainer(
            duration: AppMotion.uiFast,
            curve: Curves.easeOut,
            // 44, not 40: the minimum tap target (app-web-design
            // §7.1, premium-design-master §10). At 40 the pill was
            // the smallest tappable thing in the console.
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpace.sm : AppSpace.md,
                vertical: 8),
            decoration: BoxDecoration(
              color: selected ? cc.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
            ),
            child: Center(child: content),
          ),
        ),
      ),
    );
  }
}

// ── GradientPrimaryButton ────────────────────────────────────────────
//
// The ONE primary action of a view (premium-design-master §7: exactly
// one filled primary per viewport moment), painted in the brand's
// ice sweep — navSelectedGradient, the same gradient the console
// rail's selected item carries, so the strongest control on screen
// and the current place in navigation read as one family. White on
// its lightest stop (gold600) measures 5.95:1 — worst-stop AA pass,
// computed, not claimed (see tokens.dart navSelected).
//
// A FilledButton cannot paint a gradient, so this is Ink + InkWell:
// the splash is the press feedback (app-web-design §7.2), the
// disabled state falls back to a quiet mist fill with tertiary text
// (never a washed-out gradient pretending to be tappable).

class GradientPrimaryButton extends StatelessWidget {
  const GradientPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 52,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  /// Fill the available width (dialog footers, summary actions).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: enabled ? Colors.white : cc.textTertiary),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.button()
                .copyWith(color: enabled ? Colors.white : cc.textTertiary),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Ink(
          height: height,
          decoration: BoxDecoration(
            gradient: enabled ? AppColors.navSelectedGradient : null,
            color: enabled ? null : cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            // Token, not a raw hex: 0x2E0063BE was gold600 at 18%
            // written as a literal — the one place in this file a
            // brand colour existed without a name (2026-12-07 audit).
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: AppColors.gold600.withValues(alpha: .18),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            splashColor: Colors.white.withValues(alpha: .18),
            highlightColor: Colors.white.withValues(alpha: .08),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Center(child: content),
            ),
          ),
        ),
      ),
    );
  }
}

// ── ConsoleTabBar ─────────────────────────────────────────────────────
//
// The module tab strip, in the SegmentedFilter grammar: a contained
// mist track with pill segments, instead of the plain full-width
// Material TabBar whose labels spread edge-to-edge with a hairline
// under them. Tabs are navigation, not a filter, so the active pill
// carries the ice accent fill (white label) where a filter's active
// pill stays a quiet surface card — same track, same sizing, same
// motion, one family.
//
// Synced to a TabController (passed, or the ambient
// DefaultTabController), so the TabBarView below keeps working
// exactly as before: taps animate, swipes move the pill. Counts are
// optional and only ever fed from data a screen already loaded —
// the bar itself never fetches.

class ConsoleTabBar extends StatelessWidget {
  const ConsoleTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.counts,
  });

  final List<String> tabs;
  final TabController? controller;

  /// Per-tab counts, index-aligned with [tabs]; null entries hide.
  final List<int?>? counts;

  @override
  Widget build(BuildContext context) {
    final c = controller ?? DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          // Six tabs on a 390px phone scroll sideways inside the
          // track rather than clipping the last one off-screen.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < tabs.length; i++) _pill(c, i),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(TabController c, int i) {
    final selected = i == c.index;
    final count =
        counts != null && i < counts!.length ? counts![i] : null;
    // onAccent, not white: in the dark console gold600 is a LIGHT
    // blue (#6FB4F2) and white on it measures 2.21:1 — the active
    // tab's label was the faintest text on the bar. onAccent is
    // white in light (5.95:1 on gold600) and the dark paper in
    // dark (8.37:1), so the label flips with the fill.
    final labelStyle = AppType.bodySmall(
      color: selected ? cc.onAccent : cc.textSecondary,
    ).copyWith(
      fontSize: 13,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
    );
    return _KeepInView(
      active: selected,
      child: Semantics(
      button: true,
      selected: selected,
      label: tabs[i],
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: selected ? null : () => c.animateTo(i),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: AnimatedContainer(
            duration: AppMotion.uiFast,
            curve: Curves.easeOut,
            // 44, not 40 — same tap-target floor as SegmentedFilter.
            constraints: const BoxConstraints(minHeight: 44),
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? cc.ink800 : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
            ),
            child: Center(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: tabs[i], style: labelStyle),
                  if (count != null)
                    TextSpan(
                      text: '  $count',
                      style: labelStyle.copyWith(
                          color: selected
                              ? cc.onAccent.withValues(alpha: .72)
                              : cc.textTertiary,
                          fontWeight: FontWeight.w600),
                    ),
                ]),
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// Scrolls the tab strip so the tab that just became selected is on
/// screen: on a phone the strip is wider than the screen, and swiping
/// the page under it would otherwise select a tab nobody can see.
class _KeepInView extends StatefulWidget {
  const _KeepInView({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_KeepInView> createState() => _KeepInViewState();
}

class _KeepInViewState extends State<_KeepInView> {
  @override
  void didUpdateWidget(_KeepInView old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = mounted ? context.findRenderObject() : null;
        if (box == null) return;
        Scrollable.maybeOf(context)?.position.ensureVisible(
          box,
          alignment: 0.5,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

// ── MoneyField ────────────────────────────────────────────────────────
//
// The one money parser. Claude's S2 repairs fixed comma-typed money
// inside the existing dialogs (a typed "45,000" silently stored
// Rs 0); this is the shared widget the B4/B5 screens adopt so the
// fix lives in one place instead of per-dialog. It does NOT rewire
// any existing dialog — adoption is a later batch's decision.
//
// Grammar: commas and spaces are stripped ("45,000" and "45 000"
// both mean 45000); anything else that is not digits is rejected
// with a message that says what to type. Whole rupees only — every
// money value in this system is an int (see rs() in admin_ui.dart),
// so a decimal point is rejected rather than rounded in silence.
// Formatting for display stays with rs()/rsBare().

/// The outcome of parsing one money input: a value, an empty field,
/// or a reason it cannot be used.
class MoneyParseResult {
  const MoneyParseResult._(this.value, this.error);

  const MoneyParseResult.ok(num value) : this._(value, null);

  const MoneyParseResult.empty() : this._(null, null);

  const MoneyParseResult.invalid(String error) : this._(null, error);

  /// The parsed amount in whole rupees; null when empty or invalid.
  final num? value;

  /// The amount as a whole number, for a field that counts things.
  int? get whole => value?.round();

  /// Why the input cannot be used, in words for the operator.
  final String? error;

  bool get isValid => error == null;
  bool get isEmpty => value == null && error == null;
}

/// Parses [raw] as a whole-rupee amount. Pure and total: every input
/// produces a result, never a throw and never a silent zero.
MoneyParseResult parseMoneyInput(String raw,
    {bool allowNegative = false}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const MoneyParseResult.empty();
  var digits = trimmed.replaceAll(',', '').replaceAll(' ', '');
  var negative = false;
  if (digits.startsWith('-')) {
    negative = true;
    digits = digits.substring(1);
  }
  if (!RegExp(r'^\d+(\.\d{0,2})?$').hasMatch(digits)) {
    return const MoneyParseResult.invalid(
        'Enter an amount in digits, with up to two decimal places, '
        'e.g. 45,000 or 15,111.20.');
  }
  if (negative && !allowNegative) {
    return const MoneyParseResult.invalid(
        'This amount cannot be negative.');
  }
  final value = digits.length > 16 ? null : parseAmount(digits);
  if (value == null) {
    return const MoneyParseResult.invalid('That amount is too large.');
  }
  return MoneyParseResult.ok(negative ? -value : value);
}

/// A money input with a live "Will be saved as Rs ..." preview and
/// an inline error state. The field keeps exactly what was typed —
/// the preview does the normalising, so the operator sees the same
/// number the save will use before pressing anything.
class MoneyField extends StatefulWidget {
  const MoneyField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.allowNegative = false,
    this.enabled = true,
    this.hintText,
    this.currency = 'PKR',
    this.below = '',
    this.focusNode,
  });

  /// The currency the amount is typed in, for the preview.
  final String currency;

  /// A worked line shown under the box ("12 x 318 = SAR 3,816").
  final String below;
  final String label;

  /// Owned by the caller when given; the field creates (and disposes)
  /// its own otherwise.
  final TextEditingController? controller;

  /// Seeds the field with a comma-formatted amount when the
  /// controller starts empty.
  final num? initialValue;

  /// Fires on every keystroke with the fresh parse, so a form can
  /// enable its save button only on a usable amount.
  final ValueChanged<MoneyParseResult>? onChanged;

  final bool allowNegative;
  final bool enabled;
  final String? hintText;

  /// Given by a form that sends the typing here itself.
  final FocusNode? focusNode;

  @override
  State<MoneyField> createState() => _MoneyFieldState();
}

class _MoneyFieldState extends State<MoneyField> {
  late TextEditingController _controller;
  late bool _ownsController;
  MoneyParseResult _result = const MoneyParseResult.empty();

  MoneyParseResult _parse() => parseMoneyInput(_controller.text,
      allowNegative: widget.allowNegative);

  /// The preview follows the controller, whoever changed it: typed,
  /// filled by a calculator, or handed a different controller when
  /// the row it sits in was replaced (a picked passenger taking the
  /// empty row's place). Without this the box showed one passenger's
  /// fare while validation read another's empty controller, and the
  /// form said "Write the fare of passenger 1" over a written fare.
  void _syncResult() {
    final result = _parse();
    if (result.value == _result.value && result.error == _result.error) {
      return;
    }
    if (mounted) setState(() => _result = result);
  }

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    if (_controller.text.isEmpty && widget.initialValue != null) {
      _controller.text = rsBare(widget.initialValue!);
    }
    _result = _parse();
    _controller.addListener(_syncResult);
  }

  @override
  void didUpdateWidget(MoneyField old) {
    super.didUpdateWidget(old);
    if (widget.controller == old.controller) return;
    _controller.removeListener(_syncResult);
    if (_ownsController) _controller.dispose();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    if (_controller.text.isEmpty && widget.initialValue != null) {
      _controller.text = rsBare(widget.initialValue!);
    }
    _result = _parse();
    _controller.addListener(_syncResult);
  }

  @override
  void dispose() {
    _controller.removeListener(_syncResult);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    final result =
        parseMoneyInput(text, allowNegative: widget.allowNegative);
    setState(() => _result = result);
    widget.onChanged?.call(result);
  }

  @override
  Widget build(BuildContext context) {
    final showPreview = _result.isValid && _result.value != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label,
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          focusNode: widget.focusNode,
          enabled: widget.enabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppType.bodyDense(color: cc.textPrimary).copyWith(
              fontSize: 14,
              fontFeatures: const [FontFeature.tabularFigures()]),
          decoration: InputDecoration(
            isDense: true,
            // 48px field floor (premium-design-master §8): isDense
            // alone rendered this ~40px tall, under the compact-field
            // minimum, on the console's most-typed money input.
            constraints: const BoxConstraints(minHeight: 48),
            hintText: widget.hintText,
            errorText: _result.error,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
          ),
          onChanged: _onChanged,
        ),
        if (showPreview)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                widget.currency == 'PKR'
                    ? 'Will be saved as ${rs(_result.value!)}'
                    : 'Will be saved as ${widget.currency} '
                        '${rs(_result.value!).replaceFirst('Rs ', '')}',
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ),
        if (widget.below.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(widget.below,
                style: AppType.bodySmall(color: cc.textSecondary)
                    .copyWith(fontSize: 11.5, fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }
}

// ── Decimal input (percentages & rates) ───────────────────────────────
//
// Percentages and decimal rates are NOT whole-rupee money, so they
// must not go through MoneyField/parseMoneyInput (which rejects the
// decimal point and previews "Will be saved as Rs …"). This is the
// sibling parser for them: comma/space grouping is stripped, one
// decimal point is allowed, and anything else is rejected with a
// reason instead of the old `double.tryParse(...) ?? 0`, which
// silently saved 0% to live pricing on a typo (audit F-8/M-7).
// Range checks (e.g. 0–100 for a percentage) stay at the call site,
// which knows what the number means.

/// The outcome of parsing one decimal input: a value, an empty
/// field, or a reason it cannot be used.
class DecimalParseResult {
  const DecimalParseResult._(this.value, this.error);

  const DecimalParseResult.ok(double value) : this._(value, null);

  const DecimalParseResult.empty() : this._(null, null);

  const DecimalParseResult.invalid(String error) : this._(null, error);

  /// The parsed number; null when empty or invalid.
  final double? value;

  /// Why the input cannot be used, in words for the operator.
  final String? error;

  bool get isValid => error == null;
  bool get isEmpty => value == null && error == null;
}

/// Parses [raw] as a decimal number (a percentage, a rate). Pure and
/// total: every input produces a result, never a throw and never a
/// silent zero.
DecimalParseResult parseDecimalInput(String raw,
    {bool allowNegative = false}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const DecimalParseResult.empty();
  var s = trimmed.replaceAll(',', '').replaceAll(' ', '');
  var negative = false;
  if (s.startsWith('-')) {
    negative = true;
    s = s.substring(1);
  }
  if (!RegExp(r'^\d+(\.\d*)?$|^\.\d+$').hasMatch(s)) {
    return const DecimalParseResult.invalid(
        'Enter a number like 5 or 2.5 — digits and one decimal '
        'point only.');
  }
  if (negative && !allowNegative) {
    return const DecimalParseResult.invalid(
        'This value cannot be negative.');
  }
  final value = double.tryParse(s);
  if (value == null || !value.isFinite) {
    return const DecimalParseResult.invalid('That number is too large.');
  }
  return DecimalParseResult.ok(negative ? -value : value);
}

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// The suggestion popup for a [RawAutocomplete] field.
///
/// One widget, used by both the Umrah customizer's departure city and the
/// flight inquiry's route fields, which had two copies of the same list.
///
/// ── Why this is wrapped in ExcludeFocus ──────────────────────────────
/// The popup lives in an Overlay, above the whole app and outside the
/// page's widget tree. Left in the traversal order it became a
/// forward-only keyboard trap: on /umrah-packages, tabbing forward
/// reached the departure-city field and then never moved again —
/// measured at 49 consecutive Tab presses with the viewport not changing
/// by a single pixel. Shift+Tab still escaped, so a keyboard user could
/// go back the way they came, but they could not reach the rest of the
/// wizard, the footer, or anything after it. That is WCAG 2.1.2, and it
/// is the most consequential kind of accessibility bug: not "hard to
/// use" but "cannot leave".
///
/// Excluding the popup from traversal loses nothing, because Tab was
/// never how you pick a suggestion. RawAutocomplete binds Arrow Up and
/// Arrow Down to move the highlight and Enter to accept it, and that
/// path is unaffected — it is driven by [AutocompleteHighlightedOption],
/// not by focus.
class AutocompleteOptions extends StatelessWidget {
  const AutocompleteOptions({
    super.key,
    required this.options,
    required this.onSelected,
    this.maxHeight = 260,
    this.maxWidth = 340,
    this.icon,
  });

  final Iterable<String> options;
  final AutocompleteOnSelected<String> onSelected;
  final double maxHeight;
  final double maxWidth;

  /// Optional glyph before each suggestion (the flight route fields show
  /// a place pin).
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    // Which option Enter would accept. Neither copy of this list drew it,
    // so a keyboard user pressing Arrow Down saw nothing move and had no
    // way to know what Enter was about to choose.
    final highlighted = AutocompleteHighlightedOption.of(context);
    return ExcludeFocus(
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(AppRadius.md),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints:
                BoxConstraints(maxHeight: maxHeight, maxWidth: maxWidth),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, i) {
                final option = options.elementAt(i);
                final on = i == highlighted;
                return InkWell(
                  onTap: () => onSelected(option),
                  child: Container(
                    color: on ? AppColors.gold100 : null,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    child: Row(
                      children: [
                        if (icon != null) ...[
                          Icon(icon,
                              size: 15,
                              color:
                                  on ? AppColors.gold700 : AppColors.ink500),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            option,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: on
                                ? AppType.bodySmall(color: AppColors.gold700)
                                : AppType.bodySmall(),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

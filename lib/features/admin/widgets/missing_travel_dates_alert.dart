/// Big red alert for a visa with no travelling dates (owner, 21 Dec:
/// "jinki travel dates add na hon un par BIG RED ALERT sign hona
/// chahiye"). Red is only for this alert; the rest of the console
/// stays navy premium.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// The sign on the row itself: a solid red badge with a warning
/// triangle, impossible to miss while scanning the list.
class MissingTravelDatesBadge extends StatelessWidget {
  const MissingTravelDatesBadge({super.key, this.incomplete = false});

  /// One date is there and the other is not.
  final bool incomplete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: cc.error,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: cc.error, width: 1.5),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.warning_amber_rounded, size: 17, color: Colors.white),
        const SizedBox(width: 5),
        Text(
          incomplete ? 'DATES INCOMPLETE' : 'NO TRAVEL DATES',
          maxLines: 1,
          style: AppType.bodySmall(color: Colors.white).copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4),
        ),
      ]),
    );
  }
}

/// The count banner at the top of the screen: how many posted visas
/// have no travelling dates, in the same big red, with the way to
/// reach them. On a phone the button stands under the sentence: beside
/// it, a few letters a line were left for the words.
class MissingTravelDatesBanner extends StatelessWidget {
  const MissingTravelDatesBanner({
    super.key,
    required this.count,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final int count;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Sheet Import only (owner, 22 Dec): the banner was too big there
  /// and pushed the work down. Same red alert, one slim row.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    // On a phone the sign is small whoever asks: the sentence needs the room.
    final slim = compact || MediaQuery.sizeOf(context).width < 700;
    final button = actionLabel != null && onAction != null
        ? FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(backgroundColor: cc.error),
            child: Text(actionLabel!),
          )
        : null;
    final words = Row(children: [
      Container(
        width: slim ? 30 : 42,
        height: slim ? 30 : 42,
        decoration: BoxDecoration(color: cc.error, shape: BoxShape.circle),
        child: Icon(Icons.warning_amber_rounded,
            size: slim ? 19 : 27, color: Colors.white),
      ),
      const SizedBox(width: 12),
      Text('$count',
          style: AppType.h2(color: cc.error).copyWith(
              fontSize: slim ? 20 : 28,
              height: 1,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()])),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          message,
          style: AppType.body(color: cc.textPrimary)
              .copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    ]);
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: 14, vertical: slim ? 7 : 11),
      decoration: BoxDecoration(
        color: cc.error.withValues(alpha: cc.dark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.error, width: 2),
      ),
      // On a phone the button took the width and the sentence was
      // left one letter to a line; there it goes under the words. The
      // slim banner stays one row for longer: that is what it is for.
      child: LayoutBuilder(builder: (context, box) {
        if (button == null) return words;
        final beside =
            compact ? MediaQuery.textScalerOf(context).scale(360) : 560;
        if (box.maxWidth >= beside) {
          return Row(children: [
            Expanded(child: words),
            const SizedBox(width: 12),
            button,
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              words,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: button),
            ]);
      }),
    );
  }
}

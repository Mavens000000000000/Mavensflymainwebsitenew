/// What the Summary of a quotation must look like on a screen of the
/// console: every figure in a bar of its own, its name at the left and the
/// amount at the right, white and bold on the logo's blue, all of one size,
/// none cut, none outside the window, and the rate said once.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/design/tokens.dart';

/// A text that says [words], whichever space it keeps them together with.
Finder said(String words) => find.byWidgetPredicate(
  (w) => w is Text && (w.data ?? '').replaceAll('\u00a0', ' ') == words,
  description: '"$words"',
);

/// [bars] are (name, amount); [only]: and no other figure of a Summary.
void expectBars(
  WidgetTester t,
  List<(String, String)> bars, {
  String? rate,
  bool only = false,
}) {
  expect(t.takeException(), isNull, reason: 'nothing runs over its edge');
  final window = Offset.zero & (t.view.physicalSize / t.view.devicePixelRatio);
  final letters = <String>{};
  final edges = <double>{};
  for (final (name, amount) in bars) {
    final label = said(name), figure = said(amount);
    expect(label, findsOneWidget, reason: 'a bar says "$name"');
    expect(figure, findsOneWidget, reason: '$amount is said once');
    for (final f in [label, figure]) {
      final p = t.renderObject<RenderBox>(f);
      final rect = t.getRect(f);
      expect(
        window.contains(rect.topLeft) && window.contains(rect.bottomRight),
        isTrue,
        reason: '$f is in sight: $rect in $window',
      );
      expect(
        rect.height,
        closeTo(p.size.height, 0.01),
        reason: '$f is not shrunk to fit',
      );
    }
    final s = t.widget<Text>(figure).style!, l = t.widget<Text>(label).style!;
    for (final style in [s, l]) {
      expect(style.color, Colors.white, reason: '$name is white');
      expect(
        style.fontWeight!.value,
        greaterThanOrEqualTo(700),
        reason: '$name is bold',
      );
      letters.add('${style.fontSize}');
    }
    final bar = t.widget<Container>(
      find
          .ancestor(
            of: figure,
            matching: find.byWidgetPredicate(
              (w) => w is Container && '${w.key}'.contains('summary-'),
            ),
          )
          .first,
    );
    expect(
      (bar.decoration! as BoxDecoration).color,
      cc.dark ? AppColors.ink500 : AppColors.ink800,
      reason: '$name stands on the blue of the logo',
    );
    final a = t.getRect(figure), b = t.getRect(label);
    expect(b.right, lessThanOrEqualTo(a.left), reason: '$name, then $amount');
    expect(
      (a.center.dy - b.center.dy).abs(),
      lessThan(1),
      reason: '$name and $amount stand on one line',
    );
    edges.add(a.right);
  }
  expect(letters, hasLength(1), reason: 'all of one size: $letters');
  // One column has one edge, two by two has two.
  expect(
    edges.length,
    lessThanOrEqualTo(bars.length > 2 ? 2 : 1),
    reason: 'the amounts end at the same edge: $edges',
  );
  if (rate != null) {
    expect(
      find.textContaining(rate),
      findsOneWidget,
      reason: 'the rate is said once',
    );
  }
  if (only) {
    for (final other in [
      'Total per person',
      'Total in SAR',
      'Per person in SAR',
    ]) {
      if (bars.any((b) => b.$1.startsWith(other))) continue;
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').startsWith(other),
        ),
        findsNothing,
        reason: 'no bar for $other',
      );
    }
  }
}

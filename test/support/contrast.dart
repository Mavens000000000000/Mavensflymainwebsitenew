import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// How well [a] reads on [b], as WCAG counts it (4.5 is enough for text).
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

/// The contrast of the words [text] on the Material they stand on.
double contrastOf(WidgetTester t, Finder text) => contrast(
      t.widget<Text>(text).style!.color!,
      t
          .widget<Material>(
              find.ancestor(of: text, matching: find.byType(Material)).first)
          .color!,
    );

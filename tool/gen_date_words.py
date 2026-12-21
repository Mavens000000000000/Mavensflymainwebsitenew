#!/usr/bin/env python3
"""Writes lib/core/i18n/date_words.dart: month names, weekday names and date
patterns for the languages the app offers, copied from Flutter's own file.

Run it after a Flutter upgrade, or after adding a language to AppLang:

    python3 tool/gen_date_words.py <path to the Flutter SDK>
"""
import pathlib
import re
import sys

# en_US is the name intl gives a date format that names no language; one made
# before the first screen looks its words up under that name.
LANGUAGES = ['ar', 'bn', 'en', 'en_US', 'fr', 'id', 'ms', 'tr', 'ur']

SOURCE = 'packages/flutter_localizations/lib/src/l10n/generated_date_localizations.dart'
OUT = pathlib.Path(__file__).resolve().parent.parent / 'lib/core/i18n/date_words.dart'

HEAD = """// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in Flutter's LICENSE file.

// Written by tool/gen_date_words.py from Flutter's own date file. Do not edit
// by hand: test/flutter_words_test.dart compares it with Flutter's.

import 'package:intl/date_symbols.dart' as intl;

"""


def entry(text, key):
    start = re.search(r"^  '%s': " % re.escape(key), text, re.M)
    if not start:
        sys.exit('Flutter has no dates for %s' % key)
    end = re.compile(r"^  [)}],\n", re.M).search(text, start.start())
    return text[start.start():end.end()]


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    text = (pathlib.Path(sys.argv[1]) / SOURCE).read_text(encoding='utf-8')
    # The app's fonts have no narrow space, which Flutter puts before AM and PM.
    text = text.replace('\u202f', ' ')
    cut = text.index('datePatterns')
    cut = text.rindex('\n', 0, cut)
    symbols, patterns = text[:cut], text[cut:]
    OUT.write_text(
        HEAD
        + '/// Month and weekday names, by language.\n'
        + 'final Map<String, intl.DateSymbols> dateWords = <String, intl.DateSymbols>{\n'
        + ''.join(entry(symbols, k) for k in LANGUAGES)
        + '};\n\n'
        + '/// The order a date is written in, by language.\n'
        + 'const Map<String, Map<String, String>> datePatterns = <String, Map<String, String>>{\n'
        + ''.join(entry(patterns, k) for k in LANGUAGES)
        + '};\n',
        encoding='utf-8')


if __name__ == '__main__':
    main()

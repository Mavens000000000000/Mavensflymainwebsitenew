// The CEO's Full detail import on a screen of a given size, over the fake
// server: what the behaviour tests and the picture test both drive.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/posting_full_import.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/posting_full_import_screen.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

import 'fake_full_import_server.dart';
import 'fake_posting_server.dart';

/// The Posting Center as the server sends it to the CEO, or to others.
class FullImportCenter extends FakePostingServer {
  FullImportCenter({required this.ceo})
      : super({
          '1': visaRow('1', 'Test Visitor One', back: true),
          '2': visaRow('2', 'Test Visitor Two', back: true),
          '3': visaRow('3', 'Test Visitor Three'),
        });
  final bool ceo;

  /// The services whose rows were asked for.
  final asked = <String>[];

  @override
  Future<PostingBoard> board(String service) async {
    asked.add(service);
    final b = await super.board(service);
    return PostingBoard(
        service: b.service, fields: b.fields, template: b.template,
        rows: b.rows, agents: b.agents, vendors: b.vendors,
        batches: b.batches, reversals: b.reversals, services: b.services,
        canImport: b.canImport, canPost: b.canPost,
        canSetDates: b.canSetDates, canDelete: ceo, canFullImport: ceo);
  }
}

/// The whole Posting Center over [center], with the import behind its
/// button and [file] as the file that will be chosen.
Widget fullImportCenter(FullImportCenter center,
        {FakeFullImportServer? server, required Uint8List file}) =>
    ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(center),
        visaTravelApiProvider.overrideWithValue(center),
        fullImportApiProvider
            .overrideWithValue(server ?? FakeFullImportServer()),
        travellerFilePickerProvider.overrideWithValue(
            () async => (name: 'full-detail-dec.xlsx', bytes: file)),
        fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: rootMessengerKey,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: ServicePostingScreen()),
        ),
      ),
    );

const kFullLaptop = Size(1280, 800);
const kFullPhone = Size(390, 844), kFullSmallPhone = Size(360, 780);

class FullImportPage {
  FullImportPage(this.t, [FakeFullImportServer? server])
      : server = server ?? FakeFullImportServer();
  final WidgetTester t;
  final FakeFullImportServer server;

  /// The file the next "Choose" gives, null for a closed file window.
  ({String name, Uint8List bytes})? file;

  /// How often a finger came down since the file was chosen.
  int presses = 0;

  /// What the page gave back when it closed, and how often the list
  /// behind was told that rows were stored.
  FullImportOpen? opened;
  bool closed = false;
  int stored = 0;

  Finder key(String k) => find.byKey(ValueKey(k));
  bool has(String k) => key(k).evaluate().isNotEmpty;

  /// Every word of the page, also where it is scrolled away, and of the
  /// windows over it, with the spaces that hold an amount together read
  /// as plain ones. Rows that are not built are not among them.
  String get words => [
        for (final e
            in find.byType(RichText, skipOffstage: false).evaluate())
          (e.widget as RichText).text.toPlainText(includePlaceholders: false),
      ].join('\n').replaceAll('\u00A0', ' ');

  Future<void> open({Size size = kFullLaptop, bool dark = false}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (dark) {
      consoleBrightness.value = true;
      addTearDown(() => consoleBrightness.value = false);
    }
    await t.pumpWidget(ProviderScope(
      overrides: [
        fullImportApiProvider.overrideWithValue(server),
        fullImportAddPartyProvider.overrideWithValue(server.addParty),
        travellerFilePickerProvider.overrideWithValue(() async => file),
        fxCurrenciesProvider.overrideWith((_) async => const [
              FxCurrency('PKR', 'Pakistani Rupee', 'Rs', 0),
              FxCurrency('SAR', 'Saudi Riyal', 'SAR', 2),
              FxCurrency('USD', 'US Dollar', r'$', 2),
            ]),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: rootMessengerKey,
          navigatorKey: rootNavigatorKey,
          theme: consoleTheme(cc, AppTheme.console),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const ValueKey('open-the-import'),
                  onPressed: () async {
                    opened = await showPostingFullImport(context,
                        board: server.board(), onStored: () => stored++);
                    closed = true;
                  },
                  child: const Text('Posting Center'),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await t.tap(key('open-the-import'));
    await t.pumpAndSettle();
  }

  /// Takes the page down for a test that puts up another one, and lets its
  /// timers run: GitHub's Flutter counts those left over as a fault.
  Future<void> close() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 1));
  }

  /// Chooses [bytes] on the start page, or on the page that is open.
  Future<void> choose(Uint8List bytes,
      {String name = 'full-detail-dec.xlsx', bool settle = true}) async {
    file = (name: name, bytes: bytes);
    final button =
        has('full-import-choose') ? 'full-import-choose' : 'full-import-other';
    await reveal(button);
    await t.tap(key(button));
    settle ? await t.pumpAndSettle() : await pumps();
    presses = 0;
  }

  /// Some frames, where a wheel turns for as long as an answer is out.
  Future<void> pumps([int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> tap(String k, {bool settle = true}) async {
    await reveal(k, settle: settle);
    await t.tap(key(k).last);
    presses++;
    settle ? await t.pumpAndSettle() : await pumps();
  }

  /// Brings [k] into sight, wherever the page stands. Rows are only built
  /// where they are looked at, so the page is walked down from its top
  /// until it is there.
  Future<void> reveal(String k, {bool settle = true}) async {
    if (!has(k)) {
      // Of the import itself: the Posting Center may stand behind it.
      final page = t
          .state<ScrollableState>(find
              .descendant(
                  of: key('full-import-page-body'),
                  matching: find.byType(Scrollable))
              .first)
          .position;
      page.jumpTo(0);
      await t.pump();
      while (!has(k) && page.pixels < page.maxScrollExtent) {
        page.jumpTo(math.min(page.pixels + 400, page.maxScrollExtent));
        await t.pump();
      }
    }
    await t.ensureVisible(key(k).last);
    settle ? await t.pumpAndSettle() : await pumps();
  }

  /// An account in the window that searches them.
  Future<void> pick(String field, String option) async {
    await reveal(field);
    await t.tap(find.descendant(
        of: key(field), matching: find.byType(InputDecorator)));
    presses++;
    await t.pumpAndSettle();
    await t.tap(key('picker-option-$option'));
    presses++;
    await t.pumpAndSettle();
  }
}

// The Post window alone on a test screen, opened by its own door as the page
// opens it, with the fake server behind it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';
import 'package:mavensfly/features/admin/widgets/posting_price_block.dart';

import 'fake_posting_server.dart';
import 'posting_desk.dart';
import 'test_output.dart';

class PostWindow extends Desk {
  PostWindow._(super.t, super.size, this.server, this.fx);
  final FakePostingServer server;
  final FakeFxApi fx;

  /// What the window handed back; null while it is open.
  PostWindowResult? result;

  /// How often the window asked for the list again.
  int refreshed = 0;

  bool get isOpen => find.byType(PostToAccountDialog).evaluate().isNotEmpty;

  /// What stands on the Post button.
  String get button => t
      .widgetList<Text>(find.descendant(
          of: key('post-confirm'), matching: find.byType(Text)))
      .map((x) => x.data ?? '')
      .join();

  bool get locked =>
      t.widget<ButtonStyleButton>(key('post-confirm')).onPressed == null;

  /// Opens the window over every unposted row of [rows], worded as the fake
  /// server words them, or [asGiven]. [send] stands before the server when a
  /// test wants an answer of its own.
  static Future<PostWindow> open(WidgetTester t, List<PostingRow> rows,
      {String service = 'hotel',
      Size size = const Size(1280, 1000),
      double pixels = 1,
      bool profit = false,
      bool readable = true,
      bool asGiven = false,
      List<PostingAgent> customers = const [],
      FakeFxApi? fx,
      void Function(FakePostingServer server)? before,
      Future<PostingOutcome> Function(
              PostingRequest ask, FakePostingServer server)?
          send,
      Future<PostingRow?> Function(PostingRow row)? correct}) async {
    await t.runAsync(loadConsoleFonts);
    t.view.physicalSize = size * pixels;
    t.view.devicePixelRatio = pixels;
    addTearDown(t.view.reset);
    LastHotelBasis.forget();
    final server = FakePostingServer({for (final r in rows) r.id: r});
    before?.call(server);
    final rates = fx ?? FakeFxApi(server.roe);
    final board = _with(await server.board(service), customers);
    final w = PostWindow._(t, size, server, rates);
    await t.pumpWidget(ProviderScope(
      overrides: [
        fxApiProvider.overrideWithValue(rates),
        fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  w.result = await showPostWindow(context,
                      board: board,
                      rows: [
                        for (final r in asGiven ? rows : board.rows)
                          if (!r.posted) r,
                      ],
                      send: (ask) =>
                          send?.call(ask, server) ?? ask.postTo(server),
                      refresh: () async {
                        w.refreshed++;
                        return readable ? await server.board(service) : null;
                      },
                      correct: correct,
                      showProfit: profit);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await w.tap('open');
    return w;
  }
}

/// [b] with direct customers, whom the fake server has none of.
PostingBoard _with(PostingBoard b, List<PostingAgent> customers) =>
    PostingBoard(
      service: b.service,
      fields: b.fields,
      template: b.template,
      rows: b.rows,
      agents: b.agents,
      batches: b.batches,
      services: b.services,
      canImport: b.canImport,
      canPost: b.canPost,
      canSetDates: b.canSetDates,
      vendors: b.vendors,
      customers: customers,
      columns: b.columns,
    );

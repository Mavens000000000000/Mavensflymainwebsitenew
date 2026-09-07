/// Renders the new console surfaces to PNG so the layout can be LOOKED
/// at, not just asserted about.
///
/// Not a golden comparison — these are written with `--update-goldens`
/// and read by a human. A pixel-comparison golden on a screen this
/// young would fail on every legitimate change and get deleted within a
/// week.
///
/// ── SDK PROVENANCE ─────────────────────────────────────────────────────
///
/// These PNGs were last rendered with `--update-goldens` on
/// **Flutter 3.47.2 stable** (2026-09-07). A different stable will fail
/// them at a fraction of a percent on stroked edges alone — that is the
/// engine's anti-aliasing moving, not the layout. When the SDK moves:
/// run the suite, LOOK at test/failures/*_maskedDiff.png, confirm the
/// red is edges and not blocks, then regenerate and update this line.
@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

class _B {
  const _B(this.id, this.name, this.service, this.stage, this.days,
      this.sell, this.problem, this.done);
  final String id;
  final String name;
  final String service;
  final String stage;
  final int? days;
  final int sell;
  final String problem;
  final int done;
}

const _rows = [
  _B('MF-BKG-260823-0007', 'Ayesha Khan', 'Umrah package', 'Processing',
      3, 480000, '2 overdue: Issue visa · 1 awaiting supplier', 40),
  _B('MF-BKG-260823-0006', 'Bilal Ahmed', 'Air ticket', 'Confirmed', 5,
      145000, 'confirmed with no reference', 60),
  _B('MF-BKG-260822-0005', 'Sana Tariq', 'Hotel, Transport',
      'Ready for travel', 9, 320000, '', 100),
  _B('MF-BKG-260822-0004', 'Danish Malik', 'Visa', 'Processing', 14,
      65000, '1 awaiting supplier', 25),
  _B('MF-BKG-260821-0003', 'Hina Aslam', 'Tour', 'Confirmed', 21, 210000,
      '', 50),
  _B('MF-BKG-260820-0002', 'Usman Ghani', 'Air ticket', 'Travelling',
      -2, 98000, '', 100),
  _B('MF-BKG-260819-0001', 'Rabia Noor', 'Umrah package', 'Cancelled',
      null, 0, 'refund PKR 120000 owed', 10),
];

Color _stageColour(String s) => switch (s) {
      'Cancelled' => cc.error,
      'Ready for travel' => cc.success,
      'Travelling' => cc.ink500,
      _ => cc.warning,
    };

List<AppColumn<_B>> _columns() => [
      AppColumn(
        id: 'days',
        label: 'In',
        width: 58,
        text: (b) => b.days == null ? '—' : (b.days! < 0 ? 'gone' : '${b.days}'),
        sortKey: (b) => b.days ?? 1 << 30,
        cell: (context, b) => Text(
          b.days == null ? '—' : (b.days! < 0 ? 'gone' : '${b.days}'),
          style: AppType.bodyDense(
                  color: (b.days ?? 99) <= 5
                      ? AppColors.error
                      : AppColors.ink500)
              .copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      AppColumn(
          id: 'customer', label: 'Customer', flex: 3, text: (b) => b.name),
      AppColumn(id: 'number', label: 'Booking', flex: 3, text: (b) => b.id),
      AppColumn(
        id: 'stage',
        label: 'Status',
        width: 124,
        text: (b) => b.stage,
        cell: (context, b) => StatusPill(b.stage, _stageColour(b.stage)),
      ),
      AppColumn(
          id: 'services', label: 'Services', flex: 2, text: (b) => b.service),
      AppColumn(
        id: 'problems',
        label: 'Needs doing',
        flex: 3,
        text: (b) => b.problem,
        cell: (context, b) => b.problem.isEmpty
            ? Text('—', style: AppType.bodyDense(color: AppColors.textTertiary))
            : Text(b.problem,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodyDense(color: AppColors.error)),
      ),
      AppColumn(
        id: 'selling',
        label: 'Selling (PKR)',
        width: 110,
        numeric: true,
        text: (b) => money(b.sell),
        sortKey: (b) => b.sell,
      ),
      AppColumn(
        id: 'done',
        label: 'Done',
        // A meter needs room to be a meter. 62 left the bar 8px wide,
        // which is a dash, not a reading.
        width: 104,
        numeric: true,
        text: (b) => '${b.done}%',
        cell: (_, b) => AppMeter(b.done),
        sortKey: (b) => b.done,
      ),
    ];

/// The real app theme, so the picture is honest about colour and control
/// shapes and not just about layout — and the real CONSOLE theme in the
/// dark case, which is what a dialog and a tonal button paint from.
///
/// `fontFamily` is overridden on top of either because widgets that do
/// not go through AppType — a TextField's hint, a button's label —
/// otherwise fall back to a family that is not registered in a test and
/// paint as boxes.
ThemeData _theme(bool dark) {
  final t = dark
      ? consoleTheme(ConsolePalette.night, AppTheme.light)
      : AppTheme.light;
  return t.copyWith(
      textTheme: t.textTheme.apply(fontFamily: 'Nunito_400'));
}

Widget _screen({required bool withPeek, bool dark = false}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(dark),
      home: MediaQuery(
        data: const MediaQueryData(size: Size(1440, 900)),
        child: Scaffold(
          backgroundColor: cc.paper,
          body: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionToolbar(
                  title: 'Booking CRM',
                  subtitle: 'Every confirmed booking, and what needs doing '
                      'before the customer travels.',
                  count: 7,
                ),
                const SizedBox(height: AppSpace.md),
                Expanded(
                  child: SingleChildScrollView(
                    child: AppTable<_B>(
                      rows: _rows,
                      columns: _columns(),
                      rowId: (b) => b.id,
                      exportName: 'mavensfly-bookings',
                      searchHint: 'Booking, customer, PNR, invoice…',
                      onOpen: (b) {},
                      quickView: withPeek
                          ? (context, b) => Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(b.name,
                                      style: AppType.h3()
                                          .copyWith(fontSize: 15)),
                                  Text(b.id, style: AppType.labelSmall()),
                                  const SizedBox(height: AppSpace.sm),
                                  StatusPill(b.stage, _stageColour(b.stage)),
                                  const SizedBox(height: AppSpace.sm),
                                  DetailRow('Service', b.service),
                                  DetailRow('Travels in', '${b.days} days'),
                                  DetailRow('Selling', moneyPkr(b.sell)),
                                  DetailRow('Progress', '${b.done}% done'),
                                ],
                              )
                          : null,
                      bulkActions: [
                        AppBulkAction(
                            label: 'Assign',
                            icon: Icons.person_pin_outlined,
                            onRun: (r) async {}),
                        AppBulkAction(
                            label: 'Cancel',
                            icon: Icons.cancel_outlined,
                            destructive: true,
                            onRun: (r) async {}),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  setUpAll(() async {
    // No network in a test. Without a real font the framework falls
    // back to Ahem, which paints every glyph as a filled box — a
    // picture of the layout with none of the words in it, which is
    // worse than no picture at all.
    //
    // The brand faces are already vendored in the repo (they are what
    // the app ships), so load those: the screenshot then shows the real
    // typography rather than an approximation of it.
    GoogleFonts.config.allowRuntimeFetching = false;

    // google_fonts names its families `<Family>_<weight>` — the probe
    // said `Montserrat_700`, `Nunito_500` — so registering plain
    // "Montserrat" matches nothing and the text stays boxes. Each
    // weight is registered under the exact name a style will ask for.
    Future<void> load(String family, Map<int, String> byWeight) async {
      for (final e in byWeight.entries) {
        final loader = FontLoader('${family}_${e.key}');
        final bytes =
            await File('assets/google_fonts/${e.value}').readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
      }
    }

    await load('Montserrat', {
      400: 'Montserrat-Regular.ttf',
      500: 'Montserrat-Medium.ttf',
      600: 'Montserrat-SemiBold.ttf',
      700: 'Montserrat-Bold.ttf',
      800: 'Montserrat-ExtraBold.ttf',
    });
    await load('Nunito', {
      400: 'Nunito-Regular.ttf',
      500: 'Nunito-Medium.ttf',
      600: 'Nunito-SemiBold.ttf',
      700: 'Nunito-Bold.ttf',
      800: 'Nunito-ExtraBold.ttf',
    });

    // ── AND THE ICONS ──────────────────────────────────────────────
    //
    // The text faces were loaded and the ICON face was not, so every
    // icon in these screenshots rendered as an empty box: the search
    // affordance, Columns, Export, the row checkboxes, the peek's
    // close and Open buttons. Production was fine — flutter_test simply
    // does not put MaterialIcons in the bundle.
    //
    // That made the pictures actively misleading in the one way that
    // matters, because their whole purpose is to be LOOKED at: a
    // toolbar of three unlabelled boxes reads as broken, and a real
    // defect sitting next to it reads as more of the same. Judging
    // spacing and weight from a screenshot with no icons in it is
    // judging a different screen.
    //
    // Resolved from the SDK cache rather than vendored: it is the same
    // file the build ships, and copying it into the repo would be a
    // second copy to keep in step with the toolchain.
    for (final dir in [
      '${Platform.environment['FLUTTER_ROOT'] ?? ''}'
          '/bin/cache/artifacts/material_fonts',
      '${Platform.environment['HOME'] ?? ''}'
          '/flutter-sdk/bin/cache/artifacts/material_fonts',
    ]) {
      final f = File('$dir/MaterialIcons-Regular.otf');
      if (!f.existsSync()) continue;
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())));
      await loader.load();
      break;
    }
  });
  setUp(resetTableMemory);

  testWidgets('the booking list at 1440x900', (t) async {
    await t.binding.setSurfaceSize(const Size(1440, 900));
    await t.pumpWidget(_screen(withPeek: false));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/console-booking-list.png'));
  });

  // The same table, the other brightness. This one is the whole point
  // of the dark work being LOOKED at rather than asserted about: the
  // contrast guard proves every token clears WCAG on every ground it is
  // painted on, and proves nothing whatsoever about whether a table of
  // forty rows reads as one surface or as a pile of separate cards.
  testWidgets('the booking list in the dark console', (t) async {
    consoleBrightness.value = true;
    addTearDown(() => consoleBrightness.value = false);
    await t.binding.setSurfaceSize(const Size(1440, 900));
    await t.pumpWidget(_screen(withPeek: true, dark: true));
    await t.pumpAndSettle();
    final boxes = find.byType(Checkbox);
    await t.tap(boxes.at(1));
    await t.pump();
    await t.tap(find.text('Bilal Ahmed'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/console-booking-dark.png'));
  });

  testWidgets('the same list with a row selected and the quick view open',
      (t) async {
    await t.binding.setSurfaceSize(const Size(1440, 900));
    await t.pumpWidget(_screen(withPeek: true));
    await t.pumpAndSettle();
    // Tick two rows so the bulk bar shows, and peek at one.
    final boxes = find.byType(Checkbox);
    await t.tap(boxes.at(1));
    await t.pump();
    await t.tap(boxes.at(2));
    await t.pump();
    await t.tap(find.text('Bilal Ahmed'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/console-booking-peek.png'));
  });
}

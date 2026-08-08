import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// CinematicGrade — actual colour grading, as opposed to a luminance ramp.
///
/// THE DIAGNOSIS THIS FILE EXISTS TO FIX
///
/// The dark bands were called flat three times running, and measuring the
/// palette explains why. Every colour in tokens.dart sits between hue
/// 205° and 215°:
///
///     ink950  h=214.6  L= 7.1%      ink500  h=205.2  L=23.3%
///     ink900  h=215.1  L=12.0%      ink400  h=206.7  L=39.6%
///     ink800  h=215.4  L=17.3%      gold500 h=207.9  L=45.5%
///
/// A ten-degree spread is monochrome. Previous attempts stacked navy on
/// darker navy on lighter navy and turned the opacities up when it did
/// not read — but that varies LIGHTNESS, and lightness variation is not
/// colour grading. It is a greyscale ramp wearing a blue coat.
///
/// Grading, in the sense a colourist means it, is HUE SEPARATION between
/// the shadows and the highlights — split-toning. Warm highlights against
/// cool shadows, or here: shadows pushed toward indigo (~232°) and
/// highlights toward cyan (~192°). That is a 40° spread doing the work
/// the old 10° could not, and it is still unmistakably a navy and
/// ice-blue brand — the locked logo colours in tokens.dart are untouched.
/// Grading is light falling on the brand, not a change of brand.
///
/// The second half is GRAIN. A pure gradient bands and reads as a CSS
/// fill; film grain breaks the banding and is most of what separates an
/// expensive-looking gradient from a cheap one. premium_details.dart's
/// GrainOverlay has been disabled since July because translucent overlay
/// WIDGETS composited over the whole page as a pale veil on some GPUs —
/// a real bug, and this deliberately does not reintroduce it. The noise
/// here is drawn by the same painter, onto the same canvas, in the same
/// pass as the gradient. There is no separate translucent layer for the
/// compositor to mishandle.
/// ─────────────────────────────────────────────────────────────────────────

/// A tiled noise texture, generated once for the whole app.
///
/// 128² of RGBA is 64KB and one decode; tiling it beats drawing tens of
/// thousands of dots per frame by orders of magnitude, and beats shipping
/// a PNG asset because it costs no network request.
class _Noise {
  static ui.Image? _image;
  static bool _started = false;

  static ui.Image? get image => _image;

  static void ensure(VoidCallback onReady) {
    if (_started) return;
    _started = true;
    const size = 128;
    // Seeded so the texture is identical on every device and every run —
    // grain that changes between builds would show up as churn in visual
    // diffs for no benefit.
    final rnd = math.Random(0x5EED);
    final px = Uint8List(size * size * 4);
    for (var i = 0; i < size * size; i++) {
      // Both the VALUE and the ALPHA are baked into the texture, so the
      // grain draws with a plain srcOver and needs no blend mode or
      // colour filter at paint time.
      //
      // The first attempt drew mid-grey noise with BlendMode.overlay and
      // a modulate filter, and measured out at a pixel standard
      // deviation of 0.80 — which is to say, nothing. Two reasons, both
      // arithmetic: overlay against exactly mid-grey is a no-op by
      // definition, and modulate had already multiplied the texture's
      // alpha down to near zero before the blend ran. Grain that is
      // invisible is worse than no grain, because it costs a draw call
      // to achieve nothing.
      //
      // Half the pixels lighten, half darken, magnitude proportional to
      // distance from the midpoint. Premultiplied-safe and dependent on
      // no blend mode CanvasKit might treat differently.
      final v = rnd.nextDouble();
      final lighten = v >= 0.5;
      final mag = (lighten ? v - 0.5 : 0.5 - v) * 2; // 0..1
      final c = lighten ? 255 : 0;
      final a = (mag * 255).round();
      final o = i * 4;
      px[o] = c;
      px[o + 1] = c;
      px[o + 2] = c;
      px[o + 3] = a;
    }
    ui.decodeImageFromPixels(px, size, size, ui.PixelFormat.rgba8888, (img) {
      _image = img;
      onReady();
    });
  }
}

/// Where the light is coming from, as a fraction of the box.
enum GradeLight {
  /// Behind a left-aligned headline — the hero and the dark bands.
  upperLeft(Offset(0.28, 0.30)),

  /// Behind centred content.
  top(Offset(0.5, 0.16)),

  /// For bands whose content sits right.
  upperRight(Offset(0.74, 0.28));

  const GradeLight(this.at);
  final Offset at;
}

class CinematicGrade extends StatefulWidget {
  const CinematicGrade({
    super.key,
    this.light = GradeLight.upperLeft,
    this.intensity = 1.0,
    this.grain = 0.065,
  });

  final GradeLight light;

  /// Scales the whole grade. Bands that carry photography want less,
  /// because the photograph is already doing the tonal work.
  final double intensity;

  /// Grain strength as a layer alpha. Now that the noise actually draws
  /// this is a real dial, and a narrow one: 0.13 was tried and reads as
  /// television static rather than film stock. Around 0.065 is the point
  /// where it registers as texture without being something you look at.
  final double grain;

  @override
  State<CinematicGrade> createState() => _CinematicGradeState();
}

class _CinematicGradeState extends State<CinematicGrade> {
  @override
  void initState() {
    super.initState();
    _Noise.ensure(() {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _GradePainter(
            light: widget.light.at,
            intensity: widget.intensity,
            grain: widget.grain,
            noise: _Noise.image,
            dpr: MediaQuery.devicePixelRatioOf(context),
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// PaperGrade — the same doctrine, applied to the light two-thirds.
///
/// The dark bands were fixed by split-toning. The light ground was not: it
/// was a top-to-bottom LinearGradient from #F7FAFE to #DDE7F5, which is a
/// ten-percent lightness ramp with every stop inside 213°–216°. That is the
/// exact mistake this file's header describes — a greyscale ramp wearing a
/// blue coat — committed a second time on the other half of the page.
///
/// Measuring the built page makes it concrete. Sampling every third pixel
/// of each viewport-sized band down the homepage:
///
///     light band   L p05 0.861  p95 1.000  spread 0.139   hue 210°: 96%
///     dark band    L p05 0.088  p95 0.976  spread 0.888   hue 210°: 88%, 180°: 11%
///
/// Two readings, both bad. A whole screen with fourteen percent of tonal
/// range has no light in it — nothing catches, nothing recedes, and a card
/// two points off white against a ground one point off white separates
/// only because someone drew a hairline round it. And 96% of the chromatic
/// pixels in one thirty-degree bin is, by definition, monochrome.
///
/// So: a light SOURCE rather than a ramp, and a split-tone rather than a
/// tint. The highlight goes warm — around 38°, the amber the original
/// mavensflytravel.com carries as #f5b042 — and the shadow side stays cool
/// at ~215°. Warm light falling on cool paper is the oldest move in
/// colour grading and the whole reason a white page can read as paper in a
/// room rather than as #FFFFFF. The brand does not change; the light does.
///
/// Static by construction, painted once behind the entire scroll. A
/// full-viewport layer that repaints is the thing this codebase has been
/// burned by repeatedly — see AuroraField's history in depth_3d.dart.
class PaperGrade extends StatefulWidget {
  const PaperGrade({super.key, this.grain = 0.045});

  /// Lighter than the dark bands'. Grain reads far more loudly against a
  /// near-white ground, and at the dark side's 0.065 it tips from paper
  /// texture into visible noise.
  final double grain;

  @override
  State<PaperGrade> createState() => _PaperGradeState();
}

class _PaperGradeState extends State<PaperGrade> {
  @override
  void initState() {
    super.initState();
    _Noise.ensure(() {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _PaperGradePainter(
            grain: widget.grain,
            noise: _Noise.image,
            dpr: MediaQuery.devicePixelRatioOf(context),
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _PaperGradePainter extends CustomPainter {
  const _PaperGradePainter({
    required this.grain,
    required this.noise,
    required this.dpr,
  });

  final double grain;
  final ui.Image? noise;

  /// Device pixel ratio. See _grainMatrix — grain is a physical-pixel
  /// texture, not a logical-pixel one.
  final double dpr;

  /// The brand's paper — the value the whole light half used to be.
  static const _paper = Color(0xFFF2F6FC);

  /// Warm off-white, hue ~38°. This is the entire point: a value the
  /// palette does not contain, so the light has a temperature.
  static const _warm = Color(0xFFFFFAF1);

  /// The cool end. Deeper and bluer than the old ramp's #DDE7F5 so the
  /// tonal range across a screen is a usable third rather than a tenth.
  static const _cool = Color(0xFFD3E0F2);
  static const _coolDeep = Color(0xFFBACDE6);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final diag = math.sqrt(size.width * size.width + size.height * size.height);

    // 1. The ground. Opaque, so this layer fully owns the light half and
    //    the scaffold colour beneath it never shows through as a seam.
    canvas.drawRect(rect, Paint()..color = _paper);

    // 2. The source. High and left of centre — the same direction the
    //    dark bands are lit from, which is what makes the two halves read
    //    as one room rather than two rooms with different windows.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.30, size.height * 0.04),
          diag * 0.86,
          [
            _warm.withValues(alpha: 0.95),
            _warm.withValues(alpha: 0.42),
            _paper.withValues(alpha: 0.0),
            _cool.withValues(alpha: 0.62),
            _coolDeep.withValues(alpha: 0.88),
          ],
          const [0.0, 0.17, 0.44, 0.78, 1.0],
        ),
    );

    // 3. A cool counter-pool low and right — the shadow side of the room.
    //    Without it the falloff is radially symmetric, which reads as a
    //    vignette rather than as light coming from somewhere.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.92, size.height * 1.02),
          diag * 0.66,
          [
            _coolDeep.withValues(alpha: 0.50),
            _coolDeep.withValues(alpha: 0.0),
          ],
          const [0.0, 1.0],
        ),
    );

    // 4. Edge settle. Light pages want a fraction of what dark ones do,
    //    but they do want some: the measurement showed p95 hitting 1.000
    //    on every light band, i.e. pure white running clean to the frame.
    //    A graded frame never does that.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height / 2),
          diag * 0.5,
          [
            _coolDeep.withValues(alpha: 0.0),
            _coolDeep.withValues(alpha: 0.06),
            _coolDeep.withValues(alpha: 0.26),
          ],
          const [0.0, 0.62, 1.0],
        ),
    );

    // 5. Grain, in the same pass and on the same canvas — never a
    //    separate translucent widget layer.
    final n = noise;
    if (n != null && grain > 0) {
      canvas.saveLayer(
        rect,
        Paint()..color = Colors.white.withValues(alpha: grain.clamp(0.0, 1.0)),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.ImageShader(
            n,
            ui.TileMode.repeated,
            ui.TileMode.repeated,
            grainMatrix(dpr),
          ),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PaperGradePainter old) =>
      old.grain != grain || old.noise != noise || old.dpr != dpr;
}

/// One texel per PHYSICAL pixel, not per logical pixel.
///
/// The canvas works in logical pixels, so an unscaled image shader draws
/// each texel across `dpr` device pixels — on a 2× phone that is a 2×2
/// block, which is four times the area and reads as speckle rather than
/// as grain. Caught on a 390×844 DPR-2 capture: the light ground came out
/// visibly dirty where the same texture on desktop is invisible until you
/// look for it. Film grain is a property of the emulsion, not of the
/// viewport, and it should be the same physical size everywhere.
Float64List grainMatrix(double dpr) =>
    (Matrix4.identity()..scaleByDouble(_s(dpr), _s(dpr), 1, 1)).storage;

double _s(double dpr) => 1 / dpr.clamp(1.0, 4.0);

class _GradePainter extends CustomPainter {
  const _GradePainter({
    required this.light,
    required this.intensity,
    required this.grain,
    required this.noise,
    required this.dpr,
  });

  final Offset light;
  final double intensity;
  final double grain;
  final ui.Image? noise;

  /// See grainMatrix — grain is sized in physical pixels.
  final double dpr;

  // ── The split-tone ──────────────────────────────────────────────────
  // Shadows sit at hue ~232°, highlights at ~192°. Forty degrees apart,
  // against the palette's own ten. This is the entire reason the earlier
  // passes read as flat no matter how far the opacities were pushed.

  /// Deep indigo. Cooler and more violet than ink950's 214°, which is
  /// what stops the dark end reading as "the same blue, but darker".
  static const _shadow = Color(0xFF06081C);

  /// A second shadow note, slightly lifted, so the falloff is not a
  /// straight line from black to base.
  static const _shadowMid = Color(0xFF0B1330);

  /// Cyan. The highlight end of the split.
  static const _highlight = Color(0xFF63D2F5);

  /// Between the two — where most of the visible field actually lives.
  static const _midTone = Color(0xFF1E5C96);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final diag = math.sqrt(size.width * size.width + size.height * size.height);
    final centre = Offset(size.width * light.dx, size.height * light.dy);

    // 1. The lit field. A radial from the light source through the mid
    //    tone and out to the indigo shadow — one shader rather than a
    //    stack of overlapping discs, so the transitions are genuinely
    //    smooth instead of showing where two circles cross.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          centre,
          diag * 0.92,
          [
            // The highlight stays tight and the mid-tone light, so the
            // grade DEEPENS the frame rather than lifting it. An earlier
            // pass ran the mid at 0.34 across a quarter of the diagonal
            // and measured 13-32% lightness against a 8-16% baseline —
            // the whole field had been washed brighter, which is the
            // opposite of what a grade is for.
            _highlight.withValues(alpha: 0.26 * intensity),
            _midTone.withValues(alpha: 0.16 * intensity),
            _shadowMid.withValues(alpha: 0.66 * intensity),
            // Near-opaque at the far edge. The base inkGradient beneath
            // brightens toward the bottom-right, so a translucent shadow
            // there is fighting a rising floor and loses — the corners
            // stayed mid-navy however dark the indigo was.
            _shadow.withValues(alpha: 0.95 * intensity),
          ],
          const [0.0, 0.16, 0.46, 1.0],
        ),
    );

    // 2. Bloom. A tight, brighter core at the light source — what a real
    //    source does to the air around it, and the thing that makes the
    //    field read as lit rather than merely lighter in one corner.
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = ui.BlendMode.plus
        ..shader = ui.Gradient.radial(
          centre,
          diag * 0.34,
          [
            _highlight.withValues(alpha: 0.13 * intensity),
            _highlight.withValues(alpha: 0.0),
          ],
          const [0.0, 1.0],
        ),
    );

    // 3. Vignette, from the frame edges inward. Every graded frame has
    //    one; without it the corners stay as bright as the subject and
    //    the eye has nowhere to settle.
    //    Radius 0.5 x the diagonal is exact, not approximate: a corner
    //    sits precisely half a diagonal from the centre, so this is the
    //    radius at which the corners reach the final stop. The first
    //    version used 0.62 and the corners landed around stop 0.8 —
    //    which is why the frame lifted overall instead of deepening,
    //    measuring 14.7-32.5% lightness against a 8.4-16.5% baseline.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height / 2),
          diag * 0.5,
          [
            _shadow.withValues(alpha: 0.0),
            _shadow.withValues(alpha: 0.18 * intensity),
            _shadow.withValues(alpha: 0.66 * intensity),
          ],
          const [0.0, 0.55, 1.0],
        ),
    );

    // 4. Grain, in this same pass. Overlay blend so it darkens and
    //    lightens around the mid point instead of fogging the whole
    //    frame the way a plain white wash does.
    final n = noise;
    if (n != null && grain > 0) {
      // saveLayer with a layer-wide alpha is what scales the grain,
      // rather than a colour filter on the paint — the filter route is
      // what silently zeroed it before.
      canvas.saveLayer(
        rect,
        Paint()..color = Colors.white.withValues(alpha: grain.clamp(0.0, 1.0)),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.ImageShader(
            n,
            ui.TileMode.repeated,
            ui.TileMode.repeated,
            grainMatrix(dpr),
          ),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_GradePainter old) =>
      old.light != light ||
      old.intensity != intensity ||
      old.grain != grain ||
      old.noise != noise ||
      old.dpr != dpr;
}

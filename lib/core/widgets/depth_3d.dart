import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'cinematic_grade.dart';
import 'responsive.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Depth layer — the three-dimensional half of the landing page.
///
/// Everything here obeys the same rules as motion_effects.dart:
///  • transform + opacity for anything that runs per-frame on a widget
///  • painters live inside a RepaintBoundary and never cover the viewport
///  • pointer-driven effects are pointer-only; touch devices get the
///    static composition, which is also what reduced motion gets
///
/// The palette is deliberately narrow. tokens.dart is brand-locked to the
/// logo's navy → blue, so depth is carried by *light* — glare, spotlight,
/// drifting color pools — rather than by introducing new hues.
/// ─────────────────────────────────────────────────────────────────────────

/// True where a real pointer drives the effect: a mouse to track, and no
/// OS request to calm things down.
bool _pointerDriven(BuildContext context) =>
    !context.isMobile && !AppMotion.reduced(context);

/// ─────────────────────────────────────────────────────────────────────────
/// Tilt3D — a card that leans toward the cursor.
///
/// Real perspective, not a fake skew: the projection entry at (3,2) gives
/// the matrix a vanishing point, so the far edge genuinely foreshortens
/// and the near corner grows. A specular sheet sweeps across the surface
/// in the opposite direction, which is what sells it as a solid object
/// catching light rather than a rectangle being rotated.
///
/// The follow is asymmetric on purpose: near-instant toward the cursor,
/// slow on the way back to rest. Snapping back reads as a glitch; settling
/// reads as weight.
/// ─────────────────────────────────────────────────────────────────────────
class Tilt3D extends StatefulWidget {
  const Tilt3D({
    super.key,
    required this.child,
    this.maxTilt = 0.055,
    this.glare = true,
    this.borderRadius = AppRadius.lg,
  });

  final Widget child;

  /// Peak rotation in radians at the corners (~3.2° by default). Past
  /// roughly 0.08 the text on a card starts to look bent rather than
  /// angled, so this stays deliberately shallow.
  final double maxTilt;

  final bool glare;
  final double borderRadius;

  @override
  State<Tilt3D> createState() => _Tilt3DState();
}

class _Tilt3DState extends State<Tilt3D> {
  /// Cursor position normalised to [-1, 1] on both axes, (0,0) at center.
  Offset _p = Offset.zero;
  bool _hovering = false;

  void _update(PointerEvent e) {
    // The LAID-OUT size, not the incoming constraints.
    //
    // This read c.maxWidth / c.maxHeight from a LayoutBuilder, and a
    // Column hands its children a maxHeight of double.infinity — which
    // is what both _DepartureCard on the city pages and the estimator's
    // result panel are given. localY / infinity is 0, so p.dy pinned to
    // -1 and the card held one fixed full pitch no matter where the
    // cursor went: the effect read as broken rather than as absent.
    // `Magnetic`, further down this file, had the identical bug with a
    // far worse ending — see the note there.
    final size = context.size;
    if (size == null || size.isEmpty || !size.isFinite) return;
    setState(() {
      _p = Offset(
        (e.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        (e.localPosition.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_pointerDriven(context)) return widget.child;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onHover: _update,
      onExit: (_) => setState(() {
        _hovering = false;
        _p = Offset.zero;
      }),
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(begin: Offset.zero, end: _p),
        // Toward the cursor: fast enough to feel attached. Away:
        // long enough to feel like mass coming to rest.
        duration: Duration(milliseconds: _hovering ? 70 : 460),
        curve: _hovering ? Curves.linear : Curves.easeOutCubic,
        builder: (context, p, child) {
          final m = Matrix4.identity()
            // The vanishing point. Without this the rotations below
            // are an affine shear and the card stays flat.
            ..setEntry(3, 2, 0.0011)
            // Vertical cursor travel pitches the card, horizontal
            // travel yaws it — the axes are crossed because a card
            // leans away from the point you push.
            ..rotateX(p.dy * widget.maxTilt)
            ..rotateY(-p.dx * widget.maxTilt);
          return Transform(
            alignment: Alignment.center,
            transform: m,
            child: child,
          );
        },
        child: widget.glare
            ? Stack(
                fit: StackFit.passthrough,
                children: [
                  widget.child,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _Glare(
                        p: _p,
                        active: _hovering,
                        radius: widget.borderRadius,
                      ),
                    ),
                  ),
                ],
              )
            : widget.child,
      ),
    );
  }
}

/// The specular sheet. It travels against the tilt so the highlight
/// appears pinned to a fixed light source while the card moves under it.
class _Glare extends StatelessWidget {
  const _Glare({required this.p, required this.active, required this.radius});

  final Offset p;
  final bool active;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: active ? 1 : 0,
      duration: const Duration(milliseconds: 260),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment(-p.dx, -p.dy),
            end: Alignment(p.dx, p.dy),
            colors: const [
              Color(0x00FFFFFF),
              Color(0x1FFFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: const [0.30, 0.50, 0.70],
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// AuroraField — the color grading.
///
/// Wide radial pools of the brand blues drift on independent slow loops
/// and overlap. Because the periods are mutually prime-ish the
/// composition never visibly repeats, which is the whole point: a looping
/// background announces itself, a non-repeating one just reads as depth.
///
/// Crucially the pools grade in BOTH directions — two of them are deep
/// ink laid over the gradient, not light added to it. An additive-only
/// field (the first cut of this) lifted the whole hero toward a flat
/// bright cyan and destroyed exactly the cinematic navy it was meant to
/// enrich. Grading is contrast, not brightness.
///
/// One painter, one RepaintBoundary — the alternative (a Stack of
/// blurred Containers) costs a compositor layer per pool and was the
/// exact shape of the full-viewport-overlay bug this repo already fought.
/// ─────────────────────────────────────────────────────────────────────────
class AuroraField extends StatefulWidget {
  const AuroraField({
    super.key,
    this.opacity = 1.0,
    this.period = const Duration(seconds: 34),
  });

  final double opacity;
  final Duration period;

  @override
  State<AuroraField> createState() => _AuroraFieldState();
}

class _AuroraFieldState extends State<AuroraField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.period);

  /// Frozen rather than animated. Phones have the weakest GPUs and the
  /// smallest hero — the grading is composition and stays, the drift is
  /// the luxury and goes. Same treatment for an OS reduced-motion
  /// request, where removing the color entirely would change the design
  /// rather than calm it.
  bool _static(BuildContext context) =>
      AppMotion.reduced(context) || context.isMobile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_static(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frozen = _static(context);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, c) {
          final base = math.max(c.maxWidth, c.maxHeight);
          return Stack(
            children: [
              for (final pool in _pools)
                _Pool(
                  spec: pool,
                  base: base,
                  area: Size(c.maxWidth, c.maxHeight),
                  opacity: widget.opacity,
                  anim: frozen ? null : _c,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// (color, peak alpha, relative radius, x-amplitude, y-amplitude, rate,
/// phase). Rates are non-integer multiples of each other so the pools
/// fall out of alignment and the field never settles into a visible
/// cycle.
///
/// Deep pools are listed first so the lit ones settle on top of the
/// shadow rather than under it.
typedef _PoolSpec = (Color, double, double, double, double, double, double);

const _pools = <_PoolSpec>[
  // Grading is a RANGE, not a tint. The first pass ran shadows at 0.34
  // and lights at 0.11 and was, correctly, called flat: across a 1440px
  // hero those values move the navy by a few levels and the eye reads
  // one uniform field. A graded frame has somewhere genuinely dark and
  // somewhere genuinely lit, and the distance between them is the whole
  // effect.
  //
  // Shadow — deep enough to reach near-black in the corners, which is
  // what gives the lit centre something to be brighter THAN.
  (AppColors.ink950, 0.62, 0.78, 0.20, 0.16, 0.61, 1.4),
  (AppColors.ink950, 0.44, 0.54, 0.24, 0.19, 0.89, 3.7),
  // Light — a defined pool rather than a wash, so it reads as a source.
  // The ceiling is set by contrast, not by taste: white headline type on
  // ink800 has room before it drops under 4.5:1, and these sit behind
  // the copy column where that margin is largest.
  (AppColors.gold500, 0.26, 0.40, 0.22, 0.14, 1.00, 0.0),
  (AppColors.ink400, 0.20, 0.30, 0.26, 0.11, 1.43, 5.2),
];

/// One drifting pool.
///
/// This started as a single CustomPainter that redrew all four radial
/// gradients on every frame. Measurement said the scrim layer was taking
/// about a third of hero frame time, and the reason is structural: a
/// gradient is a shader, and re-rasterising four full-viewport shaders
/// sixty times a second is expensive on any hardware — the GPU-less box
/// it was measured on only made it obvious.
///
/// Quantising the repaint rate was the first attempt and was the wrong
/// fix: it lowers how often the raster happens without making the raster
/// cheaper, and it cannot even be exercised on a machine already running
/// below the quantisation rate.
///
/// So each pool is now painted ONCE into its own layer and moved by a
/// transform. Per frame the GPU composites four cached textures instead
/// of running four shaders. DriftingGlow in motion_effects.dart has used
/// exactly this shape in production since before this file existed,
/// which is also why the "a Stack of translucent containers caused a
/// compositor bug" warning in the header does not apply here: these are
/// bounded, RepaintBoundary'd children, not full-viewport overlays
/// stacked over the scroll view.
class _Pool extends StatelessWidget {
  const _Pool({
    required this.spec,
    required this.base,
    required this.area,
    required this.opacity,
    required this.anim,
  });

  final _PoolSpec spec;
  final double base;
  final Size area;
  final double opacity;

  /// Null freezes the pool at t = 0.
  final Animation<double>? anim;

  @override
  Widget build(BuildContext context) {
    final (color, alpha, r, ax, ay, rate, phase) = spec;
    final radius = base * r;

    // Painted once, then only ever moved. The RepaintBoundary is what
    // makes that true — without it the parent's repaint would drag the
    // gradient back into the raster on every frame.
    final disc = RepaintBoundary(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                color.withValues(alpha: alpha * opacity),
                color.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    );

    Offset centerAt(double t) {
      final a = t * 2 * math.pi * rate + phase;
      return Offset(
        area.width * (0.5 + ax * math.sin(a)),
        area.height * (0.5 + ay * math.sin(a * 1.37 + 0.8)),
      );
    }

    Widget place(Offset c) => Positioned(
          left: c.dx - radius,
          top: c.dy - radius,
          child: disc,
        );

    final a = anim;
    if (a == null) return place(centerAt(0));

    // Positioned cannot animate, so the disc is placed at its t=0 spot
    // and the drift is applied as a translation from there — a pure
    // compositor operation.
    final origin = centerAt(0);
    return Positioned(
      left: origin.dx - radius,
      top: origin.dy - radius,
      child: AnimatedBuilder(
        animation: a,
        child: disc,
        builder: (context, child) => Transform.translate(
          offset: centerAt(a.value) - origin,
          child: child,
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// CursorSpotlight — a soft pool of light that follows the cursor across a dark
/// band, the way a hand-held lamp would. On touch it renders a fixed
/// off-center pool instead of nothing: the grading should still be there,
/// it simply stops tracking.
/// ─────────────────────────────────────────────────────────────────────────
class CursorSpotlight extends StatefulWidget {
  const CursorSpotlight({
    super.key,
    required this.child,
    this.color = AppColors.gold400,
    this.opacity = 0.16,
    this.radius = 420,
  });

  final Widget child;
  final Color color;
  final double opacity;
  final double radius;

  @override
  State<CursorSpotlight> createState() => _CursorSpotlightState();
}

class _CursorSpotlightState extends State<CursorSpotlight> {
  Offset? _cursor;

  @override
  Widget build(BuildContext context) {
    final tracking = _pointerDriven(context);

    // Tracking the cursor is this widget's whole point. When motion is
    // off (touch device, reduced-motion, or the site-wide kill-switch)
    // the fallback used to paint a STATIC radial-gradient overlay across
    // the entire band anyway — a full-band texture to alpha-blend for a
    // glow nobody can move. Skip it outright: the band's own grade and
    // pattern carry the look.
    if (!tracking) return widget.child;

    Widget light(Alignment at) => IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: at,
                // Expressed against the shorter side, so the pool keeps
                // its shape instead of stretching into an ellipse on a
                // wide band.
                radius: 0.9,
                colors: [
                  widget.color.withValues(alpha: widget.opacity),
                  widget.color.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        );

    final content = Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, c) {
              if (!tracking || _cursor == null) {
                return light(const Alignment(-0.55, -0.4));
              }
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 90),
                child: light(
                  Alignment(
                    (_cursor!.dx / c.maxWidth * 2 - 1).clamp(-1.4, 1.4),
                    (_cursor!.dy / c.maxHeight * 2 - 1).clamp(-1.4, 1.4),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );

    if (!tracking) return content;
    return MouseRegion(
      opaque: false,
      onHover: (e) => setState(() => _cursor = e.localPosition),
      onExit: (_) => setState(() => _cursor = null),
      child: content,
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// Magnetic — a control that leans toward an approaching cursor before it
/// arrives. The pull is a fraction of the distance, so the button appears
/// to want the click without ever moving out from under it.
/// ─────────────────────────────────────────────────────────────────────────
class Magnetic extends StatefulWidget {
  const Magnetic({super.key, required this.child, this.strength = 0.28});

  final Widget child;

  /// Fraction of cursor offset the child travels. Above ~0.4 the target
  /// starts running away from the pointer, which costs clicks.
  final double strength;

  @override
  State<Magnetic> createState() => _MagneticState();
}

class _MagneticState extends State<Magnetic> {
  Offset _o = Offset.zero;
  bool _hovering = false;

  /// Hard ceiling on the travel, in logical pixels.
  ///
  /// Belt and braces for a control whose entire failure mode is moving
  /// out from under the click. Even if the size arithmetic below is ever
  /// wrong again, the button cannot leave its own neighbourhood.
  static const _maxTravel = 14.0;

  /// Measured from the LAID-OUT size, never from the constraints.
  ///
  /// This used to read c.maxWidth / c.maxHeight from a LayoutBuilder. A
  /// Column gives its children a maxHeight of double.infinity, and
  /// GoldButton — the site's primary CTA, the "Send Inquiry" at the foot
  /// of every enquiry form — sits in one. So the pull worked out to
  /// (localY − infinity / 2) × 0.28 = −infinity, and touching the button
  /// with a cursor translated it infinitely far up the screen: it
  /// vanished, and since the GestureDetector rides inside the same
  /// Transform, it could not be clicked either. Twenty-six screens use
  /// GoldButton, so on desktop the final submit button was invisible and
  /// dead on all of them. test/magnetic_cta_test.dart holds the line.
  void _track(PointerEvent e) {
    final size = context.size;
    if (size == null || size.isEmpty || !size.isFinite) return;
    final raw = Offset(
          e.localPosition.dx - size.width / 2,
          e.localPosition.dy - size.height / 2,
        ) *
        widget.strength;
    setState(() {
      _o = Offset(
        raw.dx.clamp(-_maxTravel, _maxTravel),
        raw.dy.clamp(-_maxTravel, _maxTravel),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_pointerDriven(context)) return widget.child;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onHover: _track,
      onExit: (_) => setState(() {
        _hovering = false;
        _o = Offset.zero;
      }),
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(begin: Offset.zero, end: _o),
        duration: Duration(milliseconds: _hovering ? 90 : 420),
        // Overshoot on release: the control springs past rest and
        // settles, which is what gives it the sense of tension.
        curve: _hovering ? Curves.linear : Curves.elasticOut,
        builder: (context, o, child) =>
            Transform.translate(offset: o, child: child),
        child: widget.child,
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// AtmosphericGround — grading for the light half of the page.
///
/// Everything between the dark bands sat on one flat fill (AppColors.paper,
/// #F2F6FC). Flat fill is why the page read as islands of card floating in
/// nothing: with no luminance change anywhere, there is no light in the
/// scene, so nothing casts, catches or recedes. The dark bands had grading
/// and the light two-thirds had none.
///
/// This is not a decorative wash. It is a light source: one broad pool
/// high on the page falling away toward the fold, a cooler settle at the
/// bottom, and a whisper of the brand blue where the two meet. Painted
/// once behind the whole scroll rather than per section, so sections read
/// as sitting IN a lit room instead of on separate sheets of paper.
///
/// Static by construction. This sits behind every pixel of the page, and
/// a full-viewport layer that repaints is the one thing this codebase has
/// repeatedly been burned by — see AuroraField's history in this file.
///
/// The intent above was right and the execution was not. What lived here
/// was a top-to-bottom LinearGradient, #F7FAFE → #DDE7F5, every stop
/// between 213° and 216°. Measured on the built page that is a fourteen
/// percent tonal range across a whole screen with 96% of its chromatic
/// pixels in one hue bin — a lightness ramp, which is precisely what
/// cinematic_grade.dart's header says is not grading.
///
/// The real thing now lives in PaperGrade: a directional light source,
/// warm highlight against cool shadow, and grain. This name stays because
/// it is what the shell and the section bands call, and because the
/// docstring above still describes what the page is supposed to feel like.
class AtmosphericGround extends StatelessWidget {
  const AtmosphericGround({super.key});

  @override
  Widget build(BuildContext context) => const PaperGrade();
}

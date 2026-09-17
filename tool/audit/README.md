# Browser audits

Five probes that drive a real Chromium against a local build. They exist
for the class of fault that has **no error message**: a focus ring that
never draws, a page that keeps moving under `prefers-reduced-motion`, a
form field that announces nothing, a layout that overflows only at 320px,
a hero photograph nobody can see. The build guards in `tool/build/` and
`tool/seo/` read source and HTML; these read pixels.

```sh
flutter build web --release --no-web-resources-cdn
node tool/seo/prerender.mjs
npx http-server build/web -p 8099 -s -c3600 --proxy 'http://127.0.0.1:8099?'   # SPA fallback

node tool/audit/smoke.mjs         # the routes boot and SAY the right things
                                  # (serves the build itself — no server needed)

node tool/audit/motion.mjs        # the page holds still, for everyone
node tool/audit/focus.mjs         # every tab stop is visible
node tool/audit/field-names.mjs   # every field announces its purpose
node tool/audit/viewports.mjs     # no overflow at 360 / 320

# the hero photo reads AND the copy over it stays legible.
# needs a local copy of the photo — see the note on the CDN below.
curl -sSL -o /tmp/hero.jpg \
  "https://images.unsplash.com/photo-1591604129939-f1efa4d9f7fa?auto=format&fit=crop&w=2560&q=80&fm=jpg"
node tool/audit/hero.mjs /tmp/hero.jpg
```

Each exits non-zero on a finding. They are **not** wired into the Docker
build: a headless browser run takes minutes per route and needs a server,
and a slow flaky check in the build path gets deleted rather than fixed.
Run them when touching layout, motion, focus or forms.

`AUDIT_BASE`, `AUDIT_BOOT_MS`, `AUDIT_STOPS` and `AUDIT_WIDTHS` override
the defaults.

### Known residual

`focus.mjs` reports **1 blind stop on `/`** and exits non-zero. It has
resisted attribution: `document.activeElement` at that stop returns a
label-sized node rather than the control the label belongs to, and an
instrumented build proved the ring does fire and does draw on the control
the probe names. The label is a semantics artefact — see the trap on
clipped rects below. It is a known unknown, not a regression, and it is
deliberately not suppressed.

---

## Read this before trusting a result

Every one of these traps produced a confident, wrong answer first. They
are listed in the order they cost the most time.

### The sandbox is not the internet

**CanvasKit downloads fonts at runtime.** Missing glyphs — emoji above
all — are fetched from `https://fonts.gstatic.com/s/` via the engine's
Noto fallback list. A browser with no route to gstatic renders them as
boxes **regardless of what the site does**.

This produced a reported-and-shipped "tofu box on the homepage" that was
purely an artefact of the environment, later reverted. The tell was
available the whole time: in the same environment CanvasKit itself and
the Firebase SDK also failed to load, from the same host.

Before believing any glyph, font or third-party-resource finding, check
that the browser can reach the network the visitor's browser can:

```sh
curl -sS -o /dev/null -w '%{http_code}\n' https://fonts.gstatic.com/s/
```

A reachable shell does not mean a reachable browser — the shell may be
going through a proxy the browser is not configured for. Both are true
here: `curl` fetches the hero photograph fine, and in the same sandbox
`new Image()` on the same URL fires `onerror`.

### Blocking the CDN blocks the renderer

`smoke.mjs` aborts `fonts.gstatic.com` so an unreachable font host does
not read as an application error. Its first version aborted
`*.gstatic.com` — and **CanvasKit itself is served from
`www.gstatic.com/flutter-canvaskit/`** unless the build passed
`--no-web-resources-cdn`. So the probe blocked the renderer, every page
painted nothing, and it reported four broken routes with a straight face.

The tell was in the console the whole time: `Failed to fetch dynamically
imported module: …/canvaskit.js`. It now fulfils that path from
`build/web/canvaskit/` — the same bytes that ship — and aborts only the
font and image hosts.

Same family as the tofu box below: **when every page fails, suspect the
harness before the application.**

### A guard that matches placeholder text can never fire

`smoke.mjs` reads the accessibility tree, because CanvasKit paints to a
canvas and there is no other text in the DOM. A `TextField`'s `hintText`
is **not** published there while the field is empty, so a check for
`e.g. HR-260718-4821` passed on a build that displayed exactly that
string. It sat next to a check that did work and read as corroboration.

The negative control caught it: planting the violation made one of the
two checks fail and the other stay green. Plant the violation. A guard
that stays green when you break the thing is not a guard.

### An absent photograph looks like an innocent scrim

The hero was reported as blurry. The first capture of it contained no
photograph at all — `images.unsplash.com` is unreachable from this
browser, so `SmartImage` was drawing its geometric fallback. Measuring
that capture would have exonerated the scrims completely, because there
was nothing left for them to bury.

`hero.mjs` therefore intercepts the CDN with `ctx.route()` and fulfils it
from a local copy, so Chromium composites the real image under the real
stack. **It exits non-zero if it intercepted nothing** — a probe that
silently measures the fallback is worse than no probe, for the same
reason a guard that cannot fail is.

Any audit that cares about remote imagery needs the same treatment.

### Verifying the wrong proposition

The tofu finding *was* double-checked: the bundled font cmaps were read
directly and reported "missing from every bundled font". That was true
and irrelevant, because the fallback is not a bundled font.

Checking something you can measure is not the same as checking the thing
you need to know. State the proposition first, then pick the measurement.

### `setSurfaceSize` does not resize the app (widget tests)

Not a browser probe, but the same family of fault and it cost more than
any of these. `tester.binding.setSurfaceSize(Size(390, 900))` resizes the
render surface and leaves the `FlutterView` that `MediaQuery` reads
alone, so the widget tree keeps building for the default 800×600.
Verified: with that call in force, `MediaQuery.sizeOf()` inside
`/contact`'s form returned **800.0**.

The result is not an inaccurate reading, it is an impossible one — the
app picks its DESKTOP layout (800 ≥ the 700 mobile breakpoint) and paints
it into a 390px surface. Everything overflows and none of it is real. An
investigation run through it produced "thirteen horizontal overflows
across nine widgets" and a claim that a CTA was 72px wide on a phone.
Measured properly that button is 290px, and there are no horizontal
overflows at 390, 800 or 1024.

Use `tester.view.physicalSize` with an explicit `devicePixelRatio`.
`test/responsive_overflow_test.dart` carries the long version.

### `scroll()` does not move this app

**`lib.mjs`'s `scroll()` has never scrolled the page.** Measured against a
fully settled build: four wheel events at the pointer, four more with the
pointer moved into the viewport, a synthetic `WheelEvent` dispatched on
`<flutter-view>`, and four `PageDown` presses each leave the frame
byte-identical. Pointer input itself is fine — hover and click drive the
forms in the other probes, and `magnetic.mjs` submits one — so this is
specific to scrolling.

Anything that reported on "mid page" was reporting on the top of the page
under another name. `motion.mjs` used to, and its `normal: moving` column
came entirely from animation rather than from having arrived anywhere. It
now uses a **1440×4200 viewport** instead, which puts the whole homepage
in one frame and needs no scrolling at all. Prefer that.

`focus.mjs`'s long-standing "1 blind stop on `/`" residual has never been
re-examined in this light and may be the same thing.

### Scroll momentum reads as animation

Sampling within a few hundred ms of a wheel event measures the scroll —
where scrolling works at all (see above). The first motion probe reported
movement under reduced motion for exactly this reason. `scroll()` in
`lib.mjs` waits it out.

### Anything animated inside the crop

A clip taken to isolate the destination strip included the pulsing
WhatsApp bubble at the right edge, so every frame differed and a working
freeze looked broken. Clip tightly, and know what else is in frame.

### Flutter's semantics rects are clipped to the viewport

An off-screen control reports a clamped rect, and merged nodes report an
ancestor's label. Ten different destinations all reported as "Cairo" at
the same coordinates; a full-viewport `1440x900` rect is a merged
ancestor, not a control.

**Labels from the semantics tree are a hint, not an identification.**

### Tab order is not stable between runs

The same index landed on "Travel date" in one run and a reference-number
field in the next. Never compare tab indices across runs; measure the
name and the pixels in the same pass.

### A string match that never matches

A test that injected `"@type":"TravelAgency"` did nothing, because the
prerendered JSON-LD is written `"@type": "TravelAgency"` — and the guard
was then credited with catching a violation that was never planted. If a
negative control does not fire, suspect the control before the code.

---

## Proving a guard can fail

A guard that cannot fail is worse than none, because it reads as
evidence. Plant the violation it exists to catch and watch it reject the
build:

```sh
# contrast: lighten a token past the WCAG floor
sed -i 's/textTertiary = Color(0xFF3F5875)/textTertiary = Color(0xFF7A8FA6)/' lib/core/design/tokens.dart
node tool/build/check_contrast.mjs   # must fail
git checkout lib/core/design/tokens.dart
```

Note that `tool/seo/prerender.mjs` uses `build/web/index.html` as its
template, so hand-editing the built homepage propagates to all 125 routes
on the next run. Re-run `flutter build web` to undo it.

## Running them

The probes import Playwright by package name (they used to hard-code one
machine's absolute path, so they could run nowhere else):

```sh
cd tool/audit && npm install     # once; downloads a Chromium unless
                                 # PLAYWRIGHT_BROWSERS_PATH points at one
node tool/audit/smoke.mjs        # against a local `flutter run -d web-server`
```

They are not wired into CI or the Docker build — they need a running
build and a browser, and read pixels, which is slower and flakier than
the source guards in tool/build. Run them by hand before a release that
touches motion, focus or narrow layouts.

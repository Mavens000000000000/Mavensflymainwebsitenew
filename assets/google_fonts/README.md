# Bundled brand fonts — and why they are subsets

> **8 December 2026: Inter joins the folder.** The owner's brief for the
> staff console orders Inter. `typography.dart` now sets every `AppType`
> role in Inter, read from the five `Inter-*.ttf` files here (Regular,
> Medium, SemiBold, Bold, ExtraBold; about 100 KB each, subset as
> below). Montserrat and Nunito STAY: the PDF documents (quotations,
> vouchers, invoices, statements) load those files directly and their
> design has not changed. `pubspec.yaml` now maps the engine's
> fallback family to `Inter-Regular.ttf` (it was `Nunito-Regular.ttf`),
> so unstyled text matches the rest. The staff host serves only
> the console (`docker/nginx.conf`), so this is a console change; the
> public website is a separate project with its own fonts.
>
> Inter was subset from the Google Fonts static files with:
> `U+0020-007E,U+00A0-017F,U+0192,U+02C6-02DC,U+2000-206F,U+2070-209F,`
> `U+20A0-20BF,U+2100-214F,U+2190-21FF,U+2200-22FF,U+2300-23FF,`
> `U+25A0-25FF,U+2600-26FF,U+2700-27BF,U+FB00-FB04` and the layout
> features `kern,liga,calt,ccmp,locl,mark,mkmk,tnum,pnum,case,frac,zero,`
> `cpsp,ss01,cv11` (`tnum` is the one that must never be dropped: every
> column of figures depends on it). `tool/build/check_glyphs.mjs` checks
> all fifteen files together, so a character the console prints must be
> in Inter as well as in the two older faces.

These are the two brand faces (`typography.dart` is brand-locked to
Montserrat for display and Nunito for body). They are bundled rather than
fetched at runtime because `google_fonts` prefers a local asset over its
CDN download, and the CDN download has failed in production before —
invisible text, which presented as a white page.

They are also **subsets**. The files Google ships carry Latin, Latin
Extended, Cyrillic, Cyrillic Extended, Greek and Vietnamese in one 366 KB
TTF. A Pakistani travel site in English and Urdu renders none of the
Cyrillic or Greek, and the browser was downloading it on every page load:

| | before | after |
|---|---|---|
| Montserrat-Bold | 365 KB | 240 KB |
| Montserrat-ExtraBold | 365 KB | 246 KB |
| Nunito-Regular | 129 KB | 87 KB |
| Nunito-Medium | 129 KB | 87 KB |
| **fetched per page load** (incl. MaterialIcons) | **1031 KB** | **701 KB** |

`google_fonts` loads these lazily — only five of the ten files are
fetched on an English page load — so the saving is real per-visit weight,
not just repo size.

## Regenerating them

If a font is ever replaced or updated, re-subset it with the SAME range.
Anything narrower has already bitten once: a first attempt dropped the
Mathematical Operators block, which took `≈` with it — the character
`PriceText` prints in front of every non-PKR amount, i.e. every price an
overseas visitor sees.

```sh
pip install fonttools
RANGE="U+0000-024F,U+0259,U+0300-036F,U+1E00-1EFF,U+2000-206F,U+2070-209F,\
U+20A0-20CF,U+2100-214F,U+2150-218F,U+2190-21FF,U+2200-22FF,U+2300-23FF,\
U+25A0-25FF,U+2600-26FF,U+FB00-FB06,U+FEFF,U+FFFD"

python3 -m fontTools.subset SOURCE.ttf \
  --unicodes="$RANGE" \
  --layout-features='*' --glyph-names --symbol-cmap --legacy-cmap \
  --notdef-glyph --notdef-outline --recommended-glyphs \
  --name-IDs='*' --name-legacy --name-languages='*' \
  --output-file=assets/google_fonts/SOURCE.ttf
```

Two flags are load-bearing:

- `--layout-features='*'` keeps `tnum`. `AppType.price` asks for tabular
  figures so a column of prices aligns on its digits and a counting-up
  number does not jitter. Drop the flag and both break silently.
- `U+0300-036F` keeps the combining diacritical marks, which is what
  keeps the `mark` / `mkmk` / `ccmp` features alive in Nunito. Without
  that range fontTools prunes them as unreachable, and decomposed
  diacritics — a CMS-entered "Türkiye" typed as u + combining diaeresis —
  would lose their mark positioning.

After regenerating, verify rather than assume: the failure mode of a bad
subset is a silently missing glyph, which renders as tofu in production
and nowhere in the analyzer.

## What is deliberately NOT bundled

Arabic-script glyphs, for Urdu and Arabic. Flutter web downloads Noto
Sans Arabic from `fonts.gstatic.com` on demand when the language is
switched — confirmed by watching the network on a language switch. That
is a runtime CDN dependency of exactly the kind the Latin faces were
bundled to avoid, and it is a considered trade rather than an oversight:
a `fonts:` family in pubspec is loaded eagerly by Flutter web, so
bundling one would put its weight on every English visitor, who are the
large majority. If Urdu traffic grows, revisit it.

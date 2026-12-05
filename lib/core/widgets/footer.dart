import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/cms_providers.dart';
import '../constants/app_constants.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'focus_ring.dart';
import '../i18n/app_lang.dart';
import 'brand_logo.dart';
import 'cinematic_grade.dart';
import 'external_links.dart';
import 'geometric_pattern.dart';
import 'responsive.dart';

class AppFooter extends ConsumerWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // Admin-editable contact details (settings/site) with built-in
    // fallbacks — nothing breaks when unset.
    final site = ref.watch(siteSettingsProvider).value;
    String setting(String key, String fallback) {
      final v = (site?[key] as String?)?.trim();
      return (v == null || v.isEmpty) ? fallback : v;
    }

    final blurb = setting('blurb', L.t(lang, 'footer.blurb'));
    final phoneDisplay = setting('phoneDisplay', AppConstants.whatsappDisplay);
    final facebookUrl = setting('facebook', AppConstants.facebookUrl);
    final instagramUrl = setting('instagram', AppConstants.instagramUrl);
    final tiktokUrl = setting('tiktok', AppConstants.tiktokUrl);
    final mobile = context.isMobile;
    return Container(
      width: double.infinity,
      color: AppColors.ink950,
      child: Stack(
        children: [
          const Positioned.fill(
            child: GeometricPattern(opacity: 0.03, cell: 120),
          ),
          // The footer was a single flat ink950 fill — the one surface on
          // the site with no tonal variation at all, and the last thing
          // anyone sees. Light from the top, since it is what the page
          // above resolves into.
          const Positioned.fill(
            child: CinematicGrade(
              light: GradeLight.top,
              intensity: 0.7,
              grain: 0.05,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xxl + 8),
            child: ContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flex(
                    direction: mobile ? Axis.vertical : Axis.horizontal,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: mobile ? 0 : 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const BrandLogo(height: 66, onDark: true),
                            const SizedBox(height: AppSpace.md),
                            Text(
                              AppConstants.tagline,
                              style: AppType.eyebrow(
                                color: AppColors.gold300,
                              ).copyWith(letterSpacing: 2),
                            ),
                            const SizedBox(height: AppSpace.md),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 340),
                              child: Text(
                                blurb,
                                style: AppType.bodySmall(
                                  color: AppColors.textOnDarkFaint,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpace.lg),
                            Wrap(
                              spacing: AppSpace.sm + 2,
                              children: [
                                _SocialButton(
                                  icon: Icons.facebook,
                                  tooltip: 'Facebook',
                                  url: facebookUrl,
                                ),
                                _SocialButton(
                                  icon: Icons.camera_alt_outlined,
                                  tooltip: 'Instagram',
                                  url: instagramUrl,
                                ),
                                _SocialButton(
                                  icon: Icons.music_note_outlined,
                                  tooltip: 'TikTok',
                                  url: tiktokUrl,
                                ),
                                _SocialButton(
                                  icon: Icons.chat,
                                  tooltip: 'WhatsApp $phoneDisplay',
                                  url: AppConstants.whatsappUrl,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: mobile ? 0 : AppSpace.xxl,
                        height: mobile ? AppSpace.xl : 0,
                      ),
                      Expanded(
                        flex: mobile ? 0 : 3,
                        child: _FooterLinks(
                          title: L.t(lang, 'footer.explore'),
                          links: {
                            'Umrah Packages': '/umrah-packages',
                            'Hajj Packages': '/hajj-packages',
                            'International Tours': '/tours',
                            'Hotels': '/hotels',
                            'Air Tickets': '/flights',
                            'Group Tickets': '/group-tickets',
                            'Transport': '/transport',
                            'Visa Assistance': '/visas',
                            'All Services & Rates': '/services',
                            'Destinations': '/destinations',
                            'Travel Guides': '/guides',
                            'News & Offers': '/news',
                          },
                        ),
                      ),
                      SizedBox(
                        width: mobile ? 0 : AppSpace.xl,
                        height: mobile ? AppSpace.xl : 0,
                      ),
                      Expanded(
                        flex: mobile ? 0 : 3,
                        child: _FooterLinks(
                          title: L.t(lang, 'footer.company'),
                          links: {
                            'My Account': '/account',
                            'Track My Request': '/track',
                            'About Us': '/about',
                            'Contact': '/contact',
                            'Reviews': '/reviews',
                            'FAQs': '/faqs',
                            'Payment Methods': '/info/payment-methods',
                            'Refund Policy': '/info/refund-policy',
                            'Terms & Conditions': '/info/terms-and-conditions',
                            'Privacy Policy': '/info/privacy-policy',
                          },
                        ),
                      ),
                      SizedBox(
                        width: mobile ? 0 : AppSpace.xxl,
                        height: mobile ? AppSpace.xl : 0,
                      ),
                      // Wider than the two link columns beside it. Those
                      // hold single words ("Hotels", "Contact"); this one
                      // holds a street address that has to appear
                      // character-for-character to match the Google
                      // Business Profile. At equal flex the line "51-B
                      // Main Maulana Shaukat Ali Road" broke across four
                      // rows and left "Road" and "B1" alone on lines of
                      // their own — the address was complete and read as
                      // damaged.
                      Expanded(
                        flex: mobile ? 0 : 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              L.t(lang, 'footer.contact'),
                              style: AppType.eyebrow(color: AppColors.gold300),
                            ),
                            const SizedBox(height: AppSpace.md + 2),
                            _ContactRow(
                              icon: Icons.chat,
                              text: phoneDisplay,
                              onTap: () => openWhatsApp(),
                            ),
                            const SizedBox(height: AppSpace.sm + 4),
                            // Site-wide NAP. The registered office was
                            // nowhere on the site — no address in the
                            // footer, the contact page or the schema —
                            // which is the single biggest thing holding
                            // back the Google Business Profile: Google
                            // ties a site to a listing by matching name,
                            // address and phone, and there was nothing
                            // to match. It also reads badly for a travel
                            // agency taking deposits to show no address.
                            _ContactRow(
                              icon: Icons.location_on_outlined,
                              text:
                                  '${AppConstants.officeStreet}\n'
                                  '${AppConstants.officeArea}\n'
                                  '${AppConstants.officeCity}',
                              // Generous on purpose. This column is
                              // narrow, so the address wraps to six or
                              // seven lines; anything tighter ellipsised
                              // mid-NAP (first "Lahore", then
                              // "Pakistan"). A truncated address is worse
                              // than none — local search matches a site
                              // to a Business Profile on the address
                              // agreeing exactly, and "Punjab, P…" agrees
                              // with nothing.
                              maxLines: 8,
                              onTap: () => openExternalWithFeedback(AppConstants.mapsUrl),
                            ),
                            const SizedBox(height: AppSpace.sm + 4),
                            _ContactRow(
                              icon: Icons.public,
                              text: 'https://mavensflytravel.com/',
                              onTap: () =>
                                  openExternalWithFeedback('https://mavensflytravel.com/'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xl + 8),
                  const Divider(color: AppColors.lineOnDark),
                  const SizedBox(height: AppSpace.md + 4),
                  Text(
                    '© ${DateTime.now().year} ${AppConstants.companyLegalName}. '
                    'All rights reserved.',
                    style: AppType.bodySmall(
                      color: AppColors.textOnDarkFaint,
                    ).copyWith(fontSize: 12),
                  ),
                  const SizedBox(height: AppSpace.sm + 4),
                  // Trust line — owner-confirmed status only (9 Nov 2026):
                  // "Government Registered", no licence number. The footer
                  // reads admin settings/site overrides first for the
                  // blurb, phone and socials — this line is a code
                  // constant, not an override field, so after deploy
                  // confirm no admin override hides or contradicts it.
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        size: 15,
                        color: AppColors.gold400,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${AppConstants.trustRegistered} — '
                          '${AppConstants.companyLegalName}',
                          style: AppType.bodySmall(
                            color: AppColors.textOnDarkMuted,
                          ).copyWith(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterLinks extends StatelessWidget {
  const _FooterLinks({required this.title, required this.links});
  final String title;
  final Map<String, String> links;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: AppType.eyebrow(color: AppColors.gold300),
        ),
        const SizedBox(height: AppSpace.md + 2),
        for (final entry in links.entries)
          _FooterLink(label: entry.key, path: entry.value),
      ],
    );
  }
}

class _FooterLink extends StatefulWidget {
  const _FooterLink({required this.label, required this.path});
  final String label;
  final String path;

  @override
  State<_FooterLink> createState() => _FooterLinkState();
}

class _FooterLinkState extends State<_FooterLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    // Every footer link was a bare GestureDetector: not in the tab
    // order and announced as plain text, so the whole secondary
    // navigation of the site was invisible to keyboard and screen
    // reader users. Flutter web renders Semantics(link:) as a real <a>.
    // The tappable region is the TEXT, and the text is 24px tall.
    //
    // Measured on a 390x844 phone, every one of the twenty-two footer
    // links came back 24px high with the 12px of separation sitting
    // OUTSIDE the gesture detector as dead space. That clears WCAG 2.5.8
    // at AA (24x24) and misses every platform guideline — Apple and
    // Material both say 44 — on the surface that carries this site's
    // entire secondary navigation, for an audience that is mostly on a
    // phone.
    //
    // The padding moves inside and becomes a minimum height instead, so
    // the space that was already there starts working as target. The
    // text still sits on the same rhythm; the link is simply four times
    // easier to hit.
    return Semantics(
      link: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _hovered = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              context.go(widget.path);
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: () => context.go(widget.path),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: AlignmentDirectional.centerStart,
            child: AnimatedDefaultTextStyle(
              duration: AppMotion.fast,
              style:
                  AppType.bodySmall(
                    color: _hovered
                        ? AppColors.gold300
                        : AppColors.textOnDarkMuted,
                  ).copyWith(
                    // Hover and focus share the gold; the underline is what
                    // makes the focused link unmistakable on a dark ground.
                    decoration: _hovered
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: AppColors.gold300,
                  ),
              child: Text(widget.label),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.text,
    required this.onTap,
    this.maxLines = 1,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  /// The postal address needs three lines. Single-line rows keep the
  /// old ellipsis behaviour so a long phone or portal label still
  /// truncates rather than wrapping raggedly.
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final multi = maxLines > 1;
    // Real tap targets on a dark ground: the ink splash barely registers
    // against the footer navy, so these rows took keyboard focus with
    // nothing visible happening. The address row was the very first tab
    // stop on the 404 page.
    return FocusRing(
      radius: AppRadius.sm,
      child: InkWell(
      onTap: onTap,
      // Same 24px target the footer links had: the row is exactly as tall
      // as one line of text. The phone number is arguably the single most
      // important tap on the whole site.
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          // Multi-line rows align the icon to the first line; centring it
          // against a three-line address floats it in the middle.
          crossAxisAlignment: multi
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Padding(
              padding: EdgeInsets.only(top: multi ? 3 : 0),
              child: Icon(icon, color: AppColors.gold400, size: 17),
            ),
            const SizedBox(width: AppSpace.sm + 2),
            Flexible(
              child: Text(
                text,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(
                  color: AppColors.textOnDarkMuted,
                ).copyWith(height: multi ? 1.5 : null),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SocialButton extends StatefulWidget {
  const _SocialButton({
    required this.icon,
    required this.tooltip,
    required this.url,
  });
  final IconData icon;
  final String tooltip;
  final String url;

  @override
  State<_SocialButton> createState() => _SocialButtonState();
}

class _SocialButtonState extends State<_SocialButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    // Icon-only and off-site. The tooltip is a mouse affordance only,
    // so the accessible name has to be set explicitly, and the link
    // role tells a screen reader this leaves the site.
    return Tooltip(
      message: widget.tooltip,
      // Tooltip contributes its own semantics node carrying the same
      // message, so leaving it on made every social icon announce
      // twice — "Facebook, Facebook". The Semantics below is the one
      // accessible name.
      excludeFromSemantics: true,
      child: Semantics(
        link: true,
        label: widget.tooltip,
        excludeSemantics: true,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          onShowFocusHighlight: (v) => setState(() => _hovered = v),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                openExternalWithFeedback(widget.url);
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: () => openExternalWithFeedback(widget.url),
            child: AnimatedContainer(
              duration: AppMotion.fast,
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _hovered
                    ? AppColors.gold500
                    : Colors.white.withValues(alpha: 0.07),
                border: Border.all(
                  color: _hovered ? AppColors.gold500 : AppColors.lineOnDark,
                ),
              ),
              child: Icon(widget.icon, color: Colors.white, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}

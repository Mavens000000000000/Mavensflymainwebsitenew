import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';

class UmrahVisaScreen extends StatelessWidget {
  const UmrahVisaScreen({super.key});

  static const _steps = [
    ('Send Documents', 'Share passport copy and photo on WhatsApp.'),
    ('We Process', 'Our team files your Umrah visa application.'),
    ('Visa Issued', 'Receive your e-visa, typically within a few working days.'),
    ('Travel Ready', 'Fly with complete guidance from our travel assistant.'),
  ];

  static const _requirements = [
    'Passport valid for at least 6 months',
    'Recent passport-size photograph (white background)',
    'CNIC / National ID number',
    'Full name and active phone number (as per passport)',
    'Bank payment receipt',
    'Confirmed hotel voucher (if required by current KSA rules)',
    'Confirmed flight ticket receipt (if available)',
    'For ladies under 45: mahram details (as per current policy)',
  ];

  static const _trust = [
    ('3–7', 'Days Processing'),
    ('99%', 'Success Rate'),
    ('24/7', 'Support'),
    ('14-Day', 'Refund Window'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'Umrah Visa Assistance',
          subtitle: 'Your Umrah visa, simplified & secure — professional '
              'processing so you can focus on your spiritual journey',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Trust strip: the numbers that matter, upfront.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    vertical: 22, horizontal: 16),
                decoration: BoxDecoration(
                  gradient: AppColors.inkGradient,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 620 ? 4 : 2;
                  final width = ((constraints.maxWidth -
                              (columns - 1) * 12) /
                          columns)
                      .clamp(0.0, double.infinity);
                  return Wrap(
                    spacing: 12,
                    runSpacing: 18,
                    children: [
                      for (final (value, label) in _trust)
                        SizedBox(
                          width: width,
                          child: Column(children: [
                            Text(value,
                                style: AppType.price(
                                        color: AppColors.gold300)
                                    .copyWith(fontSize: 26)),
                            const SizedBox(height: 3),
                            Text(label.toUpperCase(),
                                textAlign: TextAlign.center,
                                style: AppType.eyebrow(
                                        color: AppColors.textOnDarkMuted)
                                    .copyWith(
                                        fontSize: 9.5,
                                        letterSpacing: 1.6)),
                          ]),
                        ),
                    ],
                  );
                }),
              ),
              const SizedBox(height: 40),
              const Text('How it works',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.navy)),
              const SizedBox(height: 20),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 4 : 2;
                final width =
                    ((constraints.maxWidth - (columns - 1) * 16) / columns)
                        .clamp(0.0, double.infinity);
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final (i, step) in _steps.indexed)
                      SizedBox(
                        width: width,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  backgroundColor: BrandColors.gold,
                                  foregroundColor: BrandColors.navyDark,
                                  child: Text('${i + 1}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                ),
                                const SizedBox(height: 12),
                                Text(step.$1,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: BrandColors.navy)),
                                const SizedBox(height: 6),
                                Text(step.$2,
                                    style: const TextStyle(
                                        color: BrandColors.textMuted,
                                        fontSize: 13,
                                        height: 1.4)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 40),
              const Text('Required documents',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.navy)),
              const SizedBox(height: 16),
              for (final req in _requirements)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle,
                          color: BrandColors.gold, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(req)),
                    ],
                  ),
                ),
              const SizedBox(height: 40),
              const Text('Check your visa status yourself',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.navy)),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppColors.ink50,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.ink200, width: 1.2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, step) in const [
                      'Open the official Saudi visa website '
                          '(visa.mofa.gov.sa).',
                      'Enter your passport number in the first field.',
                      'Enter your first name exactly as written in your '
                          'passport.',
                      'Search — if your visa is issued, its details '
                          'appear. "No record found" means it is still '
                          'under process.',
                    ].indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 11,
                              backgroundColor: AppColors.ink500,
                              child: Text('${i + 1}',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(step)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                        'Ensure the name and passport details match your '
                        'passport exactly — or simply message us and we '
                        'will confirm your status for you.',
                        style: AppType.bodySmall(
                            color: AppColors.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Authorized channels + privacy assurance.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_user_outlined,
                      size: 20, color: AppColors.success),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        'We process Umrah visas through authorized, '
                        'officially compliant channels following the '
                        'latest Saudi guidelines. Your information and '
                        'documents are handled securely with strict '
                        'privacy protocols.',
                        style: AppType.bodySmall(
                            color: AppColors.textSecondary)),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Center(
                child: FilledButton.icon(
                  onPressed: () => openWhatsApp(service: 'umrah',
                      message:
                          'Assalam o Alaikum! I need Umrah visa assistance.'),
                  style: FilledButton.styleFrom(
                      backgroundColor: BrandColors.whatsappGreen),
                  icon: const Icon(Icons.chat),
                  label: const Text('Start My Visa on WhatsApp'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/models/inquiry.dart';
import '../../data/repositories.dart';

class ContactScreen extends ConsumerStatefulWidget {
  const ContactScreen({super.key});

  @override
  ConsumerState<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends ConsumerState<ContactScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    final inquiry = Inquiry(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      message: _message.text.trim(),
    );
    try {
      final requestRef =
          await ref.read(customerActionsProvider).submitInquiry(inquiry);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'JazakAllah! Your inquiry is received — we\'ll respond '
            'shortly. Your reference is $requestRef.'),
        backgroundColor: AppColors.success,
        // Long enough to write down. The default four seconds is not.
        duration: const Duration(seconds: 10),
      ));
      _formKey.currentState!.reset();
      _name.clear();
      _phone.clear();
      _message.clear();
    } on BackendOfflineException {
      // Backend not live yet — route the same inquiry through WhatsApp.
      await openWhatsApp(
        message: 'Assalam o Alaikum! I\'m ${inquiry.name} '
            '(${inquiry.phone}). ${inquiry.message}\n\n'
            'Ref: ${inquiry.requestRef}',
      );
    } catch (_) {
      // Anything else — a permission error, a timeout, a serialisation
      // failure. Without this the visitor tapped Send, the button
      // flickered back from "Sending…", and NOTHING happened: no
      // message, no error, no WhatsApp. The lead was dropped in silence
      // on the page whose only job is collecting leads.
      //
      // Same destination as the offline case, because the visitor's
      // intent was to send this message and WhatsApp still can.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'We could not send that just now — opening WhatsApp so your '
              'message still reaches us.'),
        ));
      }
      await openWhatsApp(
        message: 'Assalam o Alaikum! I\'m ${inquiry.name} '
            '(${inquiry.phone}). ${inquiry.message}\n\n'
            'Ref: ${inquiry.requestRef}',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Column(
      children: [
        const PageHeader(
          title: 'Contact Us',
          subtitle: 'One message away — WhatsApp, socials, or the form below',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Flex(
            direction: mobile ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: mobile ? 0 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reach us directly', style: AppType.h2()),
                    const SizedBox(height: AppSpace.lg),
                    _ContactTile(
                      icon: Icons.chat,
                      title: 'WhatsApp (fastest)',
                      value: AppConstants.whatsappDisplay,
                      onTap: () => openWhatsApp(),
                    ),
                    _ContactTile(
                      icon: Icons.facebook,
                      title: 'Facebook',
                      value: 'MavensFly Travel And Tours',
                      onTap: () => openExternal(AppConstants.facebookUrl),
                    ),
                    _ContactTile(
                      icon: Icons.camera_alt_outlined,
                      title: 'Instagram',
                      value: '\u2066@mavensflytravelandtours\u2069',
                      onTap: () =>
                          openExternal(AppConstants.instagramUrl),
                    ),
                    _ContactTile(
                      icon: Icons.business_center_outlined,
                      title: 'Travel agents (B2B)',
                      value: '\u2066mavensflyagents.com\u2069',
                      onTap: () => openExternal(AppConstants.b2bPortalUrl),
                    ),
                    // The registered office belongs on the CONTACT page,
                    // not only in the footer. Two reasons, and they point
                    // the same way: a visitor deciding whether to hand a
                    // passport to a company they found online looks for
                    // an address here first, and Google ties a site to a
                    // Business Profile by matching name, address and
                    // phone — a contact page with a phone and no address
                    // is the weakest version of that match.
                    //
                    // Same string as AppConstants, character for
                    // character, because that is the whole point: it has
                    // to agree with the footer, the schema in
                    // tool/seo/routes.mjs and every directory listing.
                    _ContactTile(
                      icon: Icons.location_on_outlined,
                      title: 'Visit the office',
                      value: '${AppConstants.officeStreet}, '
                          '${AppConstants.officeArea}, '
                          '${AppConstants.officeCity}',
                      onTap: () => openExternal(AppConstants.mapsUrl),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  width: mobile ? 0 : AppSpace.xxl,
                  height: mobile ? AppSpace.xl : 0),
              Expanded(
                flex: mobile ? 0 : 1,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg + 4),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Send an inquiry', style: AppType.h3()),
                          const SizedBox(height: AppSpace.lg),
                          TextFormField(
                            controller: _name,
                            decoration: const InputDecoration(
                                hintText: 'Your name'),
                            validator: (v) =>
                                (v == null || v.trim().length < 3)
                                    ? 'Please enter your name'
                                    : null,
                          ),
                          const SizedBox(height: AppSpace.md),
                          TextFormField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                                hintText:
                                    'Phone / WhatsApp (03xx xxxxxxx)'),
                            // Digits, not characters — see the note in
                            // booking_screen.dart. A phone number the
                            // desk cannot ring is a lost enquiry that
                            // looks like a received one.
                            validator: (v) => (v ?? '')
                                        .replaceAll(RegExp(r'[^0-9]'), '')
                                        .length <
                                    10
                                ? 'Please enter a valid number'
                                : null,
                          ),
                          const SizedBox(height: AppSpace.md),
                          TextFormField(
                            controller: _message,
                            maxLines: 5,
                            decoration: const InputDecoration(
                                hintText:
                                    'How can we help? Destination, dates, '
                                    'number of travelers…'),
                            validator: (v) =>
                                (v == null || v.trim().length < 10)
                                    ? 'Tell us a little more'
                                    : null,
                          ),
                          const SizedBox(height: AppSpace.lg),
                          GoldButton(
                            label: _sending
                                ? 'Sending…'
                                : 'Send Inquiry',
                            icon: Icons.send,
                            onPressed:
                                _sending ? () {} : () => _submit(),
                          ),
                        ],
                      ),
                    ),
                  ),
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

class _ContactTile extends StatelessWidget {
  const _ContactTile(
      {required this.icon,
      required this.title,
      required this.value,
      required this.onTap});
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Card(
        child: ListTile(
          onTap: onTap,
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: AppColors.inkGradient,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, color: AppColors.gold300, size: 22),
          ),
          title: Text(title, style: AppType.h3().copyWith(fontSize: 15)),
          subtitle: Text(value, style: AppType.bodySmall()),
          trailing: const Icon(Icons.arrow_forward,
              size: 16, color: AppColors.gold600),
        ),
      ),
    );
  }
}

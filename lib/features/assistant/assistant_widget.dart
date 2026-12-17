import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/cms_providers.dart';
import '../../data/content/services_data.dart';
import '../../data/models/inquiry.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

/// A chat action chip attached to a bot message.
class _BotAction {
  const _BotAction(this.label, {this.path, this.whatsapp});
  final String label;
  final String? path;
  final String? whatsapp;
}

class _Msg {
  const _Msg(this.text, {this.fromBot = true, this.actions = const []});
  final String text;
  final bool fromBot;
  final List<_BotAction> actions;
}

/// Floating "Mavens Assistant" bubble + chat panel. Message automation is
/// admin-controlled: greeting/fallback in settings/bot, keyword rules in
/// botRules. Unanswered chats hand off to WhatsApp and drop a lead into
/// the CRM.
class AssistantBubble extends ConsumerStatefulWidget {
  const AssistantBubble({super.key});

  @override
  ConsumerState<AssistantBubble> createState() => _AssistantBubbleState();
}

class _AssistantBubbleState extends ConsumerState<AssistantBubble> {
  bool _open = false;
  final _messages = <_Msg>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _settings =>
      ref.read(botSettingsProvider).value;

  String get _greeting {
    final g = (_settings?['greeting'] as String?)?.trim();
    return (g == null || g.isEmpty)
        ? 'Assalam o Alaikum! 👋 I\'m the Mavens Assistant. Ask me about '
            'Umrah packages, visas, hotels, tickets or transport — or tap '
            'a quick option below.'
        : g;
  }

  String get _fallback {
    final f = (_settings?['fallback'] as String?)?.trim();
    return (f == null || f.isEmpty)
        ? 'I want to get this exactly right for you — let me connect you '
            'with our team.'
        : f;
  }

  void _openPanel() {
    setState(() {
      _open = true;
      if (_messages.isEmpty) {
        _messages.add(_Msg(_greeting, actions: const [
          _BotAction('Umrah packages', path: '/umrah-packages'),
          _BotAction('Visa rates', path: '/visas'),
          _BotAction('Hotels', path: '/hotels'),
          _BotAction('Talk to a human', whatsapp: 'Assalam o Alaikum!'),
        ]));
      }
    });
  }

  void _send(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    _input.clear();
    setState(() => _messages.add(_Msg(text, fromBot: false)));
    final reply = _answer(text.toLowerCase());
    setState(() => _messages.add(reply));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  /// Answer priority: admin rules → built-in travel knowledge → handoff.
  _Msg _answer(String q) {
    bool has(List<String> words) => words.any(q.contains);

    // 1) Admin automation rules.
    final rules = (ref.read(botRulesProvider).value ?? const [])
        .where((r) => r.enabled);
    for (final rule in rules) {
      if (rule.keywords
          .any((k) => k.trim().isNotEmpty && q.contains(k.toLowerCase().trim()))) {
        return _Msg(rule.reply, actions: const [
          _BotAction('Talk to a human', whatsapp: 'Assalam o Alaikum!'),
        ]);
      }
    }

    // 2) Built-in knowledge.
    if (has(['salam', 'hello', 'hi ', 'aoa', 'assalam'])) {
      return _Msg(_greeting);
    }
    if (has(['umrah']) && has(['package', 'price', 'rate', 'cost'])) {
      final p = SampleData.umrahPackages;
      return _Msg(
        'Our Umrah packages currently start from:\n'
        '${p.map((x) => '• ${x.title} — from ${formatPkr(x.pricePkr)} (${x.durationLabel})').join('\n')}\n'
        'Every package includes visa, flights, hotels and transport.',
        actions: const [
          _BotAction('View Umrah packages', path: '/umrah-packages'),
          _BotAction('Get exact quote',
              whatsapp: 'Assalam o Alaikum! Umrah package quote please.'),
        ],
      );
    }
    if (has(['visa'])) {
      final rows = visaRates
          .map((v) =>
              '• ${v.country}: ${v.type} from ${formatPkr(v.fromPkr)} (${v.days})')
          .join('\n');
      return _Msg(
        'Visa service rates (indicative):\n$rows\n'
        'Rates change with embassies — for today\'s exact fee tap below.',
        actions: const [
          _BotAction('All visa countries', path: '/visas'),
          _BotAction('Apply now',
              whatsapp: 'Assalam o Alaikum! I need visa assistance.'),
        ],
      );
    }
    if (has(['hotel', 'room', 'makkah', 'madinah', 'accommodation'])) {
      final rows = hotelRates
          .take(4)
          .map((h) =>
              '• ${h.name} (${h.city}, ${h.distance}) — from ${formatPkr(h.perNightPkr)}/night')
          .join('\n');
      return _Msg(
        'Makkah & Madinah hotel rates (per night, indicative):\n$rows',
        actions: const [
          _BotAction('All hotel rates', path: '/hotels'),
          _BotAction('Get my dates quoted',
              whatsapp: 'Assalam o Alaikum! Hotel quote please.'),
        ],
      );
    }
    if (has(['ticket', 'flight', 'airfare', 'fly'])) {
      final rows = flightRoutes
          .take(4)
          .map((f) =>
              '• ${f.from} › ${f.to} from ${formatPkr(f.fromPkr)} (${f.airlineHint})')
          .join('\n');
      return _Msg(
        'Return airfares (indicative):\n$rows',
        actions: const [
          _BotAction('All routes', path: '/flights'),
          _BotAction('Quote my dates',
              whatsapp: 'Assalam o Alaikum! Ticket quote please.'),
        ],
      );
    }
    if (has(['transport', 'taxi', 'car', 'gmc', 'bus', 'transfer'])) {
      return _Msg(
        'We run airport transfers, Makkah\u2013Madinah intercity and Ziyarat '
        'fleets — sedans, GMCs, vans and coasters at fixed rates.',
        actions: const [
          _BotAction('Transport rates', path: '/transport'),
          _BotAction('Book a vehicle',
              whatsapp: 'Assalam o Alaikum! Transport booking please.'),
        ],
      );
    }
    if (has(['tour', 'baku', 'turkey', 'dubai', 'europe', 'honeymoon'])) {
      return _Msg(
        'We arrange international tours — Baku, Türkiye, Dubai, Malaysia, '
        'Europe and more, with visas and hotels handled.',
        actions: const [
          _BotAction('Browse tours', path: '/tours'),
          _BotAction('Destinations guide', path: '/destinations'),
        ],
      );
    }
    if (has(['contact', 'number', 'call', 'phone', 'whatsapp', 'office'])) {
      return _Msg(
        'You can reach our team 24/7:\n'
        '📞 ${AppConstants.whatsappDisplay}\n'
        '💬 WhatsApp — fastest reply',
        actions: const [
          _BotAction('Open WhatsApp', whatsapp: 'Assalam o Alaikum!'),
          _BotAction('Contact page', path: '/contact'),
        ],
      );
    }
    if (has(['pay', 'payment', 'bank', 'account'])) {
      return _Msg(
        'We accept bank transfer with receipt verification today; card and '
        'wallet payments are coming soon. Never pay to any account not '
        'confirmed on our official WhatsApp.',
        actions: const [
          _BotAction('Payment methods', path: '/info/payment-methods'),
        ],
      );
    }

    // 3) Fallback → human handoff + CRM lead.
    return _Msg(
      _fallback,
      actions: const [
        _BotAction('Continue on WhatsApp', whatsapp: ''),
        _BotAction('Request a call back', path: '::callback'),
      ],
    );
  }

  Future<void> _handleAction(_BotAction action) async {
    if (action.whatsapp != null) {
      final transcript = _messages
          .where((m) => !m.fromBot)
          .map((m) => m.text)
          .take(5)
          .join(' | ');
      await openWhatsApp(
          message: action.whatsapp!.isEmpty
              ? 'Assalam o Alaikum! I was chatting with your website '
                  'assistant about: $transcript'
              : action.whatsapp!);
      return;
    }
    if (action.path == '::callback') {
      await _callbackForm();
      return;
    }
    if (action.path != null && mounted) {
      setState(() => _open = false);
      if (mounted) context.go(action.path!);
    }
  }

  /// Mini lead-capture: name + phone → CRM inquiry with chat context.
  Future<void> _callbackForm() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Request a call back'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: name,
              decoration: const InputDecoration(hintText: 'Your name')),
          const SizedBox(height: AppSpace.md),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration:
                  const InputDecoration(hintText: 'WhatsApp / phone')),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Request call')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final transcript = _messages
        .map((m) => '${m.fromBot ? 'Bot' : 'Visitor'}: ${m.text}')
        .join('\n');
    try {
      await ref.read(customerActionsProvider).submitInquiry(Inquiry(
            name: name.text.trim(),
            phone: phone.text.trim(),
            message: 'AI Assistant call-back request.\n--- chat ---\n'
                '$transcript',
          ));
      if (mounted) {
        setState(() => _messages.add(const _Msg(
            'JazakAllah! Your call-back request is with our team — '
            'expect a call shortly, in shaa Allah.')));
      }
    } on BackendOfflineException {
      await openWhatsApp(
          message: 'Assalam o Alaikum! Call back please — '
              '${name.text.trim()}, ${phone.text.trim()}');
    } catch (_) {
      // Any other failure. The assistant answers in the chat, so say so
      // there — a silent no-op after someone has typed their number is
      // the worst possible ending to this conversation.
      if (mounted) {
        setState(() => _messages.add(const _Msg(
            'I could not file that just now — opening WhatsApp so your '
            'request still reaches the team.')));
      }
      await openWhatsApp(
          message: 'Assalam o Alaikum! Call back please — '
              '${name.text.trim()}, ${phone.text.trim()}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        (ref.watch(botSettingsProvider).value?['enabled'] as bool?) ?? true;
    if (!enabled) return const SizedBox.shrink();
    final width = MediaQuery.sizeOf(context).width;
    final panelWidth = width < 430 ? width - 24.0 : 372.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_open)
          Container(
            width: panelWidth,
            height: 520,
            margin: const EdgeInsets.only(bottom: AppSpace.sm),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              boxShadow: AppShadows.hover,
              border: Border.all(color: AppColors.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                // Header
                Container(
                  decoration:
                      const BoxDecoration(gradient: AppColors.inkGradient),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md, vertical: AppSpace.sm + 4),
                  child: Row(children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.gold500.withValues(alpha: .18),
                        border: Border.all(color: AppColors.gold400),
                      ),
                      child: const Icon(Icons.support_agent,
                          color: AppColors.gold300, size: 19),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Mavens Assistant',
                              style: AppType.h3(color: Colors.white)
                                  .copyWith(fontSize: 15)),
                          Text('Usually replies instantly',
                              style: AppType.bodySmall(
                                      color: AppColors.textOnDarkFaint)
                                  .copyWith(fontSize: 10.5)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _open = false),
                      icon: const Icon(Icons.close,
                          color: Colors.white70, size: 18),
                    ),
                  ]),
                ),
                // Messages
                Expanded(
                  child: Container(
                    color: AppColors.paper,
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(AppSpace.md),
                      itemCount: _messages.length,
                      itemBuilder: (context, i) =>
                          _MessageBubble(
                              msg: _messages[i],
                              onAction: _handleAction),
                    ),
                  ),
                ),
                // Input
                Container(
                  padding: const EdgeInsets.all(AppSpace.sm),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border:
                        Border(top: BorderSide(color: AppColors.line)),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        onSubmitted: _send,
                        decoration: const InputDecoration(
                          hintText: 'Type your question…',
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                      ),
                    ),
                    Material(
                      color: AppColors.ink800,
                      shape: const CircleBorder(),
                      child: Semantics(
                        button: true,
                        label: 'Send message',
                        excludeSemantics: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _send(_input.text),
                          child: const Padding(
                            padding: EdgeInsets.all(9),
                            child: Icon(Icons.send,
                                color: AppColors.gold300, size: 17),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        // Bubble
        Material(
          shape: const CircleBorder(),
          elevation: 6,
          color: Colors.transparent,
          // The launcher is icon-only and its icon flips with state, so
          // both the name and the expanded/collapsed state have to be
          // stated outright.
          child: Semantics(
            button: true,
            expanded: _open,
            label: _open ? 'Close travel assistant' : 'Open travel assistant',
            excludeSemantics: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _open ? setState(() => _open = false) : _openPanel(),
              child: Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.inkGradient,
                ),
                // Not auto_awesome. That glyph is this site's mark for
                // "plan my trip" — the header CTA, the mobile dock's
                // raised centre button and the planner's custom-trip
                // card all use it. On a phone the dock button and this
                // launcher sit about 40px apart, both navy circles with
                // the same sparkles, and they go to different places.
                // One icon, one meaning.
                child: Icon(
                    _open ? Icons.keyboard_arrow_down : Icons.support_agent,
                    color: AppColors.gold300,
                    size: 26),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.msg, required this.onAction});
  final _Msg msg;
  final void Function(_BotAction) onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: Column(
        crossAxisAlignment:
            msg.fromBot ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 290),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md, vertical: AppSpace.sm + 2),
            decoration: BoxDecoration(
              color: msg.fromBot ? Colors.white : AppColors.ink800,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(14),
                topRight: const Radius.circular(14),
                bottomLeft: Radius.circular(msg.fromBot ? 4 : 14),
                bottomRight: Radius.circular(msg.fromBot ? 14 : 4),
              ),
              border: msg.fromBot
                  ? Border.all(color: AppColors.line)
                  : null,
            ),
            child: Text(
              msg.text,
              style: AppType.bodySmall(
                      color: msg.fromBot
                          ? AppColors.textPrimary
                          : Colors.white)
                  .copyWith(fontSize: 13.5, height: 1.5),
            ),
          ),
          if (msg.actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in msg.actions)
                    ActionChip(
                      onPressed: () => onAction(a),
                      backgroundColor: AppColors.gold100,
                      side: const BorderSide(color: AppColors.gold400),
                      labelStyle: AppType.bodySmall(
                              color: AppColors.gold700)
                          .copyWith(
                              fontSize: 12, fontWeight: FontWeight.w600),
                      label: Text(a.label),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

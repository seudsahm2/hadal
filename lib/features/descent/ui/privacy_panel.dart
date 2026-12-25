import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/monetization/ads/ad_consent.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:material_ui/material_ui.dart';

const _data = [
  'Offline play keeps your progress on this phone.',
  'Online play saves your pilot name, races with their controls, rank, '
      'friends, blocks and reports, when you were last online, and a copy of '
      'your progress. Quick messages are not saved.',
  'Signing in with Google saves your e-mail address. No other pilot sees it.',
  'After a crash, Google Firebase gets the phone model, a number for this '
      'installation and what went wrong.',
  'Deleting your account removes all of it. Finished races stay for the '
      'others, without your name.',
];

const _ads = [
  'Google shows the ads. It gets data about the phone, such as its internet '
      'address.',
  'Everybody gets ads as for a teenager: not chosen from your interests.',
  'You choose the ads that pay a reward. A short one may come between two '
      'offline races, never during a race.',
  'You can play everything without watching one.',
];

/// The rules, what the game knows about a pilot, and the ads.
class PrivacyPanel extends StatefulWidget {
  const PrivacyPanel({super.key, required this.onBack, this.consent});
  final VoidCallback onBack;
  final AdConsent? consent;

  @override
  State<PrivacyPanel> createState() => _PrivacyPanelState();
}

class _PrivacyPanelState extends State<PrivacyPanel> {
  late final AdConsent _consent = widget.consent ?? AdConsent.instance;
  int _page = 0;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      RibbonPanel(
        title: 'PRIVACY AND RULES',
        titleSize: 24,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  for (final (i, label) in const [
                    'Your data',
                    'Ads',
                    'Online rules',
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: OnlineChoice(
                        label,
                        size: 14,
                        selected: _page == i,
                        onTap: () => setState(() => _page = i),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // As high as the longest page, so nothing jumps between them.
            SizedBox(
              height: 216,
              child: switch (_page) {
                0 => const _Lines(_data),
                1 => ListenableBuilder(
                  listenable: _consent,
                  builder: (_, _) => _Lines(
                    _ads,
                    below: _consent.hasChoices
                        ? ChunkyButton(
                            label: 'CHANGE MY AD CHOICE',
                            tone: ChunkyTone.teal,
                            height: 46,
                            fontSize: 15,
                            onTap: () => TapGate.run(_consent.change),
                          )
                        : null,
                  ),
                ),
                _ => const _Lines(OnlineRules.lines),
              },
            ),
          ],
        ),
      ),
      Positioned(
        right: 12,
        top: 10,
        child: Semantics(
          button: true,
          label: 'Back',
          child: HIconButton(
            icon: Icons.arrow_back_rounded,
            size: 36,
            onTap: widget.onBack,
          ),
        ),
      ),
    ],
  );
}

class _Lines extends StatelessWidget {
  const _Lines(this.lines, {this.below});
  final List<String> lines;
  final Widget? below;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(line, style: HUi.body(14)),
        ),
      if (below case final button?) ...[const Spacer(), button],
    ],
  );
}

/// Asked once, before a pilot goes online for the first time. True when the
/// pilot agrees, now or earlier.
Future<bool> acceptOnlineRules(BuildContext context) async {
  if (OnlineRules.accepted) return true;
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: FitPanel(
        maxWidth: 620,
        child: RibbonPanel(
          title: 'BEFORE YOU RACE ONLINE',
          titleSize: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Lines(OnlineRules.lines),
              Text(
                'What the game saves about you is in Account, under Privacy '
                'and rules. Offline play needs none of this.',
                style: HUi.body(12, color: HUi.mist),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ChunkyButton(
                      label: 'NOT NOW',
                      tone: ChunkyTone.steel,
                      height: 50,
                      fontSize: 16,
                      onTap: () => Navigator.pop(context, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ChunkyButton(
                      label: 'I AGREE',
                      tone: ChunkyTone.teal,
                      height: 50,
                      fontSize: 16,
                      onTap: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (yes != true) return false;
  await OnlineRules.accept();
  return true;
}

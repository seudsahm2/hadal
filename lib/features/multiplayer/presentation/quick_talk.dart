import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/muted_pilots.dart';
import 'package:hadal/features/multiplayer/domain/quick_message.dart';
import 'package:hadal/features/multiplayer/presentation/choice_dialog.dart';
import 'package:material_ui/material_ui.dart';

IconData _icon(QuickMessage m) => switch (m) {
  QuickMessage.ahoy => Icons.waving_hand_rounded,
  QuickMessage.luck => Icons.anchor_rounded,
  QuickMessage.ready => Icons.scuba_diving_rounded,
  QuickMessage.moment => Icons.hourglass_bottom_rounded,
  QuickMessage.flown => Icons.military_tech_rounded,
  QuickMessage.close => Icons.waves_rounded,
  QuickMessage.blub => Icons.bubble_chart_rounded,
  QuickMessage.again => Icons.replay_rounded,
};

/// Opens the quick messages. Nothing where nobody would hear them.
class TalkButton extends ConsumerWidget {
  const TalkButton(this.session, {super.key});
  final BattleSession session;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final quiet = ref.read(mutedProvider).everybody;
    // Null inside stands for the switch, since every message is a value.
    final chosen = await choose<(QuickMessage?,)>(
      context,
      'Say something',
      [
        for (final m in QuickMessage.values)
          Choice((m,), m.text, icon: _icon(m), tone: ChunkyTone.teal),
      ],
      corner: Choice(
        (null,),
        quiet ? 'Show all messages' : 'Hide all messages',
        icon: quiet
            ? Icons.chat_bubble_outline_rounded
            : Icons.speaker_notes_off_rounded,
      ),
      note: quiet ? 'You do not see what others say.' : null,
    );
    switch (chosen) {
      case (final m?,):
        session.say(m);
      case (null,):
        ref.read(mutedProvider.notifier).muteEverybody(!quiet);
      case null:
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => session.maySay
      ? Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Semantics(
            button: true,
            label: 'Quick messages',
            child: HIconButton(
              icon: ref.watch(mutedProvider).everybody
                  ? Icons.speaker_notes_off_rounded
                  : Icons.chat_bubble_rounded,
              size: 38,
              onTap: () => _open(context, ref),
            ),
          ),
        )
      : const SizedBox();
}

/// What a pilot just said, or null. Muted and blocked pilots say nothing here.
Widget? saidBy(
  BuildContext context,
  WidgetRef ref,
  BattleSession session,
  int i, {
  required bool own,
}) {
  final muted = ref.watch(mutedProvider);
  final blocked = friendsOnScreen(context, ref)?.blocked ?? const [];
  final name = session.nameAt(i), message = session.saidBy(i);
  if (message == null ||
      !own && (muted.hides(name) || blocked.contains(name))) {
    return null;
  }
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(
      children: [
        Icon(_icon(message), size: 13, color: HUi.gold),
        const SizedBox(width: 4),
        Text(message.text, style: HUi.body(12, color: HUi.gold)),
      ],
    ),
  );
}

/// A pilot's name, with what they just said under it.
class PilotLine extends StatelessWidget {
  const PilotLine({super.key, required this.name, this.said});
  final Widget name;
  final Widget? said;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [name, ?said],
  );
}

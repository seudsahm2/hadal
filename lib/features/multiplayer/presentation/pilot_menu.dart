import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/muted_pilots.dart';
import 'package:hadal/features/multiplayer/data/rivals.dart';
import 'package:hadal/features/multiplayer/presentation/choice_dialog.dart';
import 'package:material_ui/material_ui.dart';

const offlineText = 'That did not work. Check your connection.';

void tellPilot(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );

/// Changes something about another pilot and says what came of it, unless this
/// one went on to something else meanwhile.
Future<void> actOnFriend(
  BuildContext context,
  WidgetRef ref,
  String function,
  Map<String, Object?> params,
  String Function(String? answer) text, {
  bool Function()? stillHere,
}) async {
  String said;
  try {
    said = text(await ref.read(friendsProvider.notifier).act(function, params));
  } catch (_) {
    said = offlineText;
  }
  if (!context.mounted || stillHere?.call() == false) return;
  tellPilot(context, said);
}

Future<void> askFriend(BuildContext context, WidgetRef ref, String name) =>
    actOnFriend(context, ref, 'ask_friend', {
      'p_name': name,
    }, (answer) => askedText(name, answer));

Future<void> blockPilot(
  BuildContext context,
  WidgetRef ref,
  String name,
  bool block,
) => actOnFriend(context, ref, 'block_pilot', {
  'p_name': name,
  'p_block': block,
}, (_) => block ? '$name is blocked.' : '$name is not blocked any more.');

enum _Do { compare, ask, drop, rival, mute, report, block }

/// Everything a pilot can do about another one.
Future<void> openPilotMenu(
  BuildContext context,
  WidgetRef ref,
  String name, {
  VoidCallback? onCompare,
}) async {
  // Unknown without a connection. What cannot be done then says so.
  final home = ref.read(friendsProvider).valueOrNull;
  final friend = home?.isFriend(name) == true;
  final blocked = home?.blocked.contains(name) == true;
  final rival = home?.rivals.contains(name) == true;
  final muted = ref.read(mutedProvider).names.contains(name);
  final choice = await choose(
    context,
    name,
    [
      if (onCompare != null)
        const Choice(
          _Do.compare,
          'Side by side',
          icon: Icons.compare_arrows_rounded,
        ),
      if (friend)
        const Choice(
          _Do.drop,
          'Remove friend',
          icon: Icons.person_remove_rounded,
        )
      else if (home?.named == true && !blocked && !home!.waiting.contains(name))
        const Choice(
          _Do.ask,
          'Add friend',
          icon: Icons.person_add_alt_1_rounded,
          tone: ChunkyTone.teal,
        ),
      if (home != null && !blocked)
        Choice(
          _Do.rival,
          rival ? 'Not a rival' : 'Mark as rival',
          icon: rival ? Icons.star_rounded : Icons.star_outline_rounded,
        ),
      Choice(
        _Do.mute,
        muted ? 'Show messages' : 'Mute',
        icon: muted
            ? Icons.chat_bubble_outline_rounded
            : Icons.speaker_notes_off_rounded,
      ),
      Choice(
        _Do.block,
        blocked ? 'Unblock' : 'Block',
        icon: blocked ? Icons.lock_open_rounded : Icons.block_rounded,
      ),
      const Choice(_Do.report, 'Report', icon: Icons.flag_rounded),
    ],
    note:
        'Blocked pilots cannot send you requests, invites or messages. '
        'Nobody is told that you mark, mute, block or report them.',
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _Do.compare:
      onCompare!();
    case _Do.ask:
      await askFriend(context, ref, name);
    case _Do.drop:
      await actOnFriend(context, ref, 'drop_friend', {
        'p_name': name,
      }, (_) => '$name is not your friend any more.');
    case _Do.rival:
      await actOnFriend(context, ref, 'mark_rival', {
        'p_name': name,
        'p_yes': !rival,
      }, (answer) => markedText(name, answer));
    case _Do.mute:
      ref.read(mutedProvider.notifier).mute(name, !muted);
      tellPilot(
        context,
        muted
            ? 'You see messages from $name again.'
            : 'You do not see messages from $name any more.',
      );
    case _Do.block:
      await blockPilot(context, ref, name, !blocked);
    case _Do.report:
      await _report(context, ref, name);
  }
}

Future<void> _report(BuildContext context, WidgetRef ref, String name) async {
  final reason = await choose(
    context,
    'Report $name',
    const [
      Choice('name', 'Offensive name'),
      Choice('cheating', 'Cheating'),
      Choice('unfair', 'Unfair flying'),
    ],
    note:
        'We look at the last race you two flew. A report alone changes '
        'nothing for them.',
  );
  if (reason == null || !context.mounted) return;
  await actOnFriend(context, ref, 'report_pilot', {
    'p_name': name,
    'p_reason': reason,
  }, (answer) => reportedText(name, answer));
}

/// A pilot in a list of a race or room. A tap opens the menu about them.
class PilotTap extends ConsumerWidget {
  const PilotTap(this.name, {super.key, required this.child});

  /// Null for an empty seat and for the pilot of this phone.
  final String? name;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = this.name;
    if (name == null) return child;
    return Semantics(
      button: true,
      label: 'More about $name',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openPilotMenu(context, ref, name),
        child: Row(
          children: [
            Expanded(child: child),
            const SizedBox(width: 4),
            Icon(
              Icons.more_vert_rounded,
              size: 14,
              color: HUi.mist.withValues(alpha: .7),
            ),
          ],
        ),
      ),
    );
  }
}

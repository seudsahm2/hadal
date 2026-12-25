import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_menu.dart';
import 'package:hadal/features/multiplayer/presentation/quick_talk.dart';
import 'package:material_ui/material_ui.dart';

/// A private room: who is here and ready, and the race the host has set.
class RoomPanel extends StatelessWidget {
  const RoomPanel({super.key, required this.session, required this.onLeave});
  final BattleSession session;
  final VoidCallback onLeave;

  List<int> get _others => [
    for (var i = 0; i < session.count; i++)
      if (!session.isHost(i)) i,
  ];

  /// What everybody is waiting for. The host decides it, this only says it.
  String get _next {
    final s = session;
    if (s.reconnecting) return 'Connection lost. Returning to the room…';
    if (s.count == 1) {
      return s.duel
          ? 'Send the code to your rival'
          : 'Send the code to your friends';
    }
    if (!s.host && !s.ready) return 'Press READY if you agree with the race';
    if (s.mayStart) {
      return s.host
          ? 'Everyone is ready'
          : 'Waiting for ${s.hostName} to start';
    }
    final missing = _others.where(
      (i) => !s.readySeats.contains(i) || s.awaySeats.contains(i),
    );
    return missing.length == 1
        ? 'Waiting for ${s.nameAt(missing.first)}'
        : 'Waiting for ${missing.length} pilots';
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final mayChange = s.host && !s.reconnecting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: HSurface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < s.roomSize; i += 2)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _Place(s, i)),
                        const SizedBox(width: 14),
                        Expanded(child: _Place(s, i + 1)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 7,
              child: _Choice(
                options: const ['1 LAP', '2 LAPS', '3 LAPS'],
                chosen: s.laps - 1,
                onChoose: mayChange ? (i) => s.chooseLaps(i + 1) : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: _Choice(
                options: const ['GROUP', '1V1'],
                chosen: s.duel ? 1 : 0,
                onChoose: mayChange && s.count <= 2
                    ? (i) => s.chooseDuel(i == 1)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          _next,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: HUi.body(15),
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Expanded(
              flex: 7,
              child: s.host
                  ? ChunkyButton(
                      label: 'START RACE',
                      enabled: s.mayStart && !s.reconnecting,
                      height: 54,
                      fontSize: 16,
                      onTap: s.startNow,
                    )
                  : ChunkyButton(
                      label: s.ready ? 'NOT READY' : 'READY',
                      icon: s.ready ? null : Icons.check_rounded,
                      tone: s.ready ? ChunkyTone.steel : ChunkyTone.gold,
                      enabled: !s.reconnecting,
                      height: 54,
                      fontSize: 16,
                      onTap: () => s.setReady(!s.ready),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: ChunkyButton(
                label: 'LEAVE ROOM',
                tone: ChunkyTone.steel,
                height: 54,
                fontSize: 13,
                onTap: onLeave,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Place extends ConsumerWidget {
  const _Place(this.session, this.index);
  final BattleSession session;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session;
    final taken = index < s.count;
    final own = taken && s.isMine(index);
    final (String state, Color color) = !taken
        ? ('', HUi.mist)
        : s.awaySeats.contains(index)
        ? ('AWAY', HUi.coral)
        : s.isHost(index)
        ? ('HOST', HUi.gold)
        : s.readySeats.contains(index)
        ? ('READY', HUi.teal)
        : ('NOT READY', HUi.mist);
    return PilotTap(
      taken && !own ? s.nameAt(index) : null,
      child: Row(
        children: [
          Icon(
            taken ? Icons.person_rounded : Icons.person_outline_rounded,
            size: 18,
            color: taken ? color : HUi.mist.withValues(alpha: .5),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: PilotLine(
              said: taken ? saidBy(context, ref, s, index, own: own) : null,
              name: Text(
                taken ? s.nameAt(index) : 'Open seat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HUi.body(
                  14,
                  color: own
                      ? HUi.teal
                      : taken
                      ? HUi.white
                      : HUi.mist.withValues(alpha: .6),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(state, style: HUi.body(10, color: color)),
        ],
      ),
    );
  }
}

/// One of a few. Without [onChoose] it only shows what was chosen.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.options,
    required this.chosen,
    required this.onChoose,
  });
  final List<String> options;
  final int chosen;
  final ValueChanged<int>? onChoose;

  @override
  Widget build(BuildContext context) => HSurface(
    cut: 8,
    dim: onChoose == null,
    padding: const EdgeInsets.all(3),
    child: SizedBox(
      height: 34,
      child: Row(
        children: [
          for (final (i, option) in options.indexed)
            Expanded(
              child: Semantics(
                button: onChoose != null,
                selected: i == chosen,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onChoose == null || i == chosen
                      ? null
                      : () {
                          if (!TapGate.accept()) return;
                          HUi.tap();
                          onChoose!(i);
                        },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      color: i == chosen
                          ? HUi.teal.withValues(
                              alpha: onChoose == null ? .16 : .26,
                            )
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        option,
                        style: HUi.body(
                          12,
                          color: i == chosen
                              ? HUi.teal
                              : HUi.mist.withValues(
                                  alpha: onChoose == null ? .45 : 1,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

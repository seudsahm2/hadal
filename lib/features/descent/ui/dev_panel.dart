import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Developer tools: unlock everything, pick the Quick Race ocean, perf
/// overlay, reset. Only reachable when DevMode is enabled (hidden gesture).
class DevPanel extends ConsumerStatefulWidget {
  const DevPanel({super.key});

  @override
  ConsumerState<DevPanel> createState() => _DevPanelState();
}

class _DevPanelState extends ConsumerState<DevPanel> {
  final dev = DevMode.instance;

  @override
  void initState() {
    super.initState();
    dev.addListener(_changed);
  }

  @override
  void dispose() {
    dev.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  void _toast(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(milliseconds: 1400)),
    );
  }

  Widget _toggle(String title, String sub, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
        dense: true,
        value: value,
        onChanged: onChanged,
        activeThumbColor: HUi.gold,
        title: HText(title, size: 16, align: TextAlign.left),
        subtitle: Text(sub, style: HUi.body(12)),
      );

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final ctl = ref.read(descentProgressProvider.notifier);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 520),
        child: Material(
          color: const Color(0xF2061A2C),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: HUi.gold, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.developer_mode_rounded, color: HUi.gold),
                    const SizedBox(width: 8),
                    const HText('DEVELOPER TOOLS', size: 22, color: HUi.gold),
                    const Spacer(),
                    Text('rank ${p.rank} · ${p.lumen} L · ${p.pearls} P · ${p.ownedShips.length} ships',
                        style: HUi.body(12)),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    children: [
                      _toggle('UNLOCK ALL', 'Every career series + event and every ocean open (stars stay real)',
                          dev.unlockAll, (v) => dev.unlockAll = v),
                      _toggle('PERFORMANCE OVERLAY', 'Frame-time graphs (UI + raster) during races',
                          dev.perfOverlay, (v) => dev.perfOverlay = v),
                      const SizedBox(height: 4),
                      HText('QUICK RACE OCEAN', size: 15, align: TextAlign.left, color: HUi.teal),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('AUTO'),
                            selected: dev.ocean < 0,
                            onSelected: (_) => dev.ocean = -1,
                          ),
                          for (final o in OceanId.values)
                            ChoiceChip(
                              label: Text('${o.index + 1} ${o.label}'),
                              selected: dev.ocean == o.index,
                              onSelected: (_) => dev.ocean = o.index,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ChunkyButton(
                              label: 'GRANT EVERYTHING',
                              sublabel: 'all ships + pilots maxed · rank 5000 · currency',
                              height: 58,
                              fontSize: 16,
                              onTap: () {
                                ctl.devGrantEverything();
                                _toast('Everything granted');
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ChunkyButton(
                              label: 'RESET PROGRESS',
                              sublabel: 'new-player save (tap twice)',
                              tone: ChunkyTone.coral,
                              height: 58,
                              fontSize: 16,
                              onTap: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Reset all progress?'),
                                    content: const Text('Career, ships, currency and rank go back to a new player.'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
                                      TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('RESET')),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  ctl.devReset();
                                  _toast('Progress reset');
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (p.developer)
                        TextButton(
                          onPressed: () {
                            ctl.devMakeReal();
                            _toast('This save now counts as real play');
                          },
                          child: Text(
                            'DEVELOPER SAVE, NOT SAVED ONLINE. TAP TO TREAT IT AS REAL PLAY',
                            style: HUi.body(12, color: HUi.gold),
                          ),
                        ),
                      TextButton(
                        onPressed: () {
                          dev.enabled = false;
                          Navigator.of(context).pop();
                        },
                        child: Text('HIDE DEVELOPER MODE (tap the HADAL title 7× to bring it back)',
                            style: HUi.body(12)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

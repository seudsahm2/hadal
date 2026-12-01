import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/career_screens.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:material_ui/material_ui.dart';

class GarageScreen extends ConsumerStatefulWidget {
  const GarageScreen({super.key});

  @override
  ConsumerState<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends ConsumerState<GarageScreen> with SingleTickerProviderStateMixin {
  late final PageController _pc;
  late int _index;
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void initState() {
    super.initState();
    _index = ShipSpec.all.indexWhere((s) => s.id == ref.read(descentProgressProvider).ship);
    _pc = PageController(initialPage: _index, viewportFraction: 0.62);
  }

  @override
  void dispose() {
    _pc.dispose();
    _bob.dispose();
    super.dispose();
  }

  void _toast(String msg, {Color color = HUi.coral}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF062A45),
        content: HText(msg, size: 16, color: color),
        duration: const Duration(milliseconds: 1400),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final ctrl = ref.read(descentProgressProvider.notifier);
    final ship = ShipSpec.all[_index];
    final owned = p.ownedShips.contains(ship.id);
    final cls = p.classOf(ship.id);
    final levels = p.levelsOf(ship.id);
    final selected = p.ship == ship.id;

    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(title: 'GARAGE', trailing: CurrencyBar(progress: p)),
              SizedBox(
                height: 230,
                child: PageView.builder(
                  controller: _pc,
                  itemCount: ShipSpec.all.length,
                  onPageChanged: (i) {
                    HUi.tap();
                    setState(() => _index = i);
                  },
                  itemBuilder: (_, i) {
                    final s = ShipSpec.all[i];
                    final have = p.ownedShips.contains(s.id);
                    return AnimatedBuilder(
                      animation: _bob,
                      builder: (_, child) => Transform.translate(
                        offset: Offset(0, i == _index ? math.sin(_bob.value * math.pi * 2) * 6 : 0),
                        child: child,
                      ),
                      child: AnimatedScale(
                        scale: i == _index ? 1 : 0.72,
                        duration: const Duration(milliseconds: 220),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 190,
                              height: 190,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(colors: [
                                  (s.tintArgb == 0 ? HUi.teal : Color(s.tintArgb | 0xFF000000)).withValues(alpha: 0.45),
                                  Colors.transparent,
                                ]),
                              ),
                            ),
                            ColorFiltered(
                              colorFilter: have
                                  ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                                  : const ColorFilter.mode(Color(0xFF05101A), BlendMode.srcATop),
                              child: Image.asset(
                                'assets/images/${s.sprite}',
                                height: 210,
                                cacheHeight: 600,
                                color: s.tintArgb == 0 ? null : Color(s.tintArgb),
                                colorBlendMode: BlendMode.srcATop,
                              ),
                            ),
                            if (!have) const Icon(Icons.lock_rounded, color: Colors.white, size: 50),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HText(ship.name, size: 34, color: HUi.gold),
                  const SizedBox(width: 10),
                  _ClassMedal(classIndex: cls),
                ],
              ),
              Text(ship.blurb, style: HUi.body(14, color: HUi.mist)),
              const SizedBox(height: 10),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    children: [
                      RibbonPanel(
                        title: 'UPGRADES',
                        titleSize: 20,
                        padding: const EdgeInsets.fromLTRB(12, 28, 12, 12),
                        child: Column(
                          children: [
                            for (final stat in ShipStat.values)
                              _StatRow(
                                stat: stat,
                                rating: ShipLoadout.rating(ship, stat, cls, levels[stat.index]),
                                level: levels[stat.index],
                                cost: ShipClass.upgradeCost(cls, levels[stat.index]),
                                owned: owned,
                                onUpgrade: () {
                                  if (ctrl.upgrade(ship.id, stat)) {
                                    HapticFeedback.mediumImpact();
                                    HadalAudioEngine.instance.playSfx(HadalSfx.pickup);
                                  } else {
                                    _toast('NOT ENOUGH LUMEN');
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (owned && ctrl.canReforge(ship.id))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ChunkyButton(
                            label: 'REFORGE → ${ShipClass.names[cls + 1]}',
                            sublabel: '${ShipClass.reforgeCost(cls)} Lumen · stats reset, power jumps',
                            icon: Icons.local_fire_department_rounded,
                            height: 70,
                            onTap: () {
                              if (ctrl.reforge(ship.id)) {
                                HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
                                _toast('HULL REFORGED: ${ShipClass.names[cls + 1]} CLASS', color: HUi.gold);
                              } else {
                                _toast('NOT ENOUGH LUMEN');
                              }
                            },
                          ),
                        ),
                      if (owned)
                        ChunkyButton(
                          label: selected ? 'SELECTED' : 'SELECT',
                          tone: selected ? ChunkyTone.teal : ChunkyTone.gold,
                          icon: selected ? Icons.check_rounded : Icons.play_arrow_rounded,
                          height: 66,
                          onTap: () => ctrl.selectShip(ship.id),
                        )
                      else
                        _UnlockButton(ship: ship, onBuy: () {
                          if (ctrl.buyShip(ship.id)) {
                            HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
                          } else {
                            _toast(ship.unlock == ShipUnlockKind.pearls ? 'NOT ENOUGH PEARLS' : 'NOT ENOUGH LUMEN');
                          }
                        }),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClassMedal extends StatelessWidget {
  const _ClassMedal({required this.classIndex});
  final int classIndex;

  @override
  Widget build(BuildContext context) {
    const colors = [
      [Color(0xFF9FB7CC), Color(0xFF4B6A85)],
      [Color(0xFFF5B98A), Color(0xFFB0602A)],
      [Color(0xFFEFF4FA), Color(0xFF8FA3B8)],
      [Color(0xFFFFE27A), Color(0xFFE0A100)],
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors[classIndex]),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 4, offset: Offset(0, 3))],
      ),
      child: HText(ShipClass.names[classIndex], size: 15, stroke: const Color(0xFF2A1E06)),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.stat,
    required this.rating,
    required this.level,
    required this.cost,
    required this.owned,
    required this.onUpgrade,
  });

  final ShipStat stat;
  final double rating;
  final int level;
  final int cost;
  final bool owned;
  final VoidCallback onUpgrade;

  IconData get _icon => switch (stat) {
    ShipStat.acceleration => Icons.speed_rounded,
    ShipStat.topSpeed => Icons.keyboard_double_arrow_down_rounded,
    ShipStat.handling => Icons.swap_horiz_rounded,
    ShipStat.strength => Icons.shield_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final maxed = level >= ShipClass.maxLevel;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(_icon, color: HUi.teal, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stat.label, style: HUi.body(13, weight: FontWeight.w900)),
                const SizedBox(height: 4),
                Container(
                  height: 14,
                  decoration: BoxDecoration(
                    color: HUi.ink,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: const Color(0x556FE3FF)),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (rating / 1.1).clamp(0.05, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        gradient: const LinearGradient(colors: [HUi.goldDeep, HUi.gold]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    for (var i = 0; i < ShipClass.maxLevel; i++)
                      Container(
                        width: 16,
                        height: 6,
                        margin: const EdgeInsets.only(right: 3),
                        decoration: BoxDecoration(
                          color: i < level ? HUi.lumen : const Color(0x44FFFFFF),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 112,
            child: maxed
                ? const _MaxPill()
                : Opacity(
                    opacity: owned ? 1 : 0.4,
                    child: GestureDetector(
                      onTap: owned ? onUpgrade : null,
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5BE38E), Color(0xFF1FA85A)]),
                          border: Border.all(color: const Color(0xFFB9FFD0), width: 2),
                          boxShadow: const [BoxShadow(color: Color(0xFF0E5E31), offset: Offset(0, 4))],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            HText('$cost', size: 18, stroke: const Color(0xFF0B4424)),
                            const SizedBox(width: 4),
                            Image.asset('assets/images/lumen_crystal.png', height: 22, cacheHeight: 64),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MaxPill extends StatelessWidget {
  const _MaxPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: const Color(0xFF2C4A64),
        border: Border.all(color: const Color(0xFF8FB3D0), width: 2),
      ),
      child: const Center(child: HText('MAX', size: 20)),
    );
  }
}

class _UnlockButton extends StatelessWidget {
  const _UnlockButton({required this.ship, required this.onBuy});
  final ShipSpec ship;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    switch (ship.unlock) {
      case ShipUnlockKind.lumen:
        return ChunkyButton(label: 'BUY · ${ship.price} LUMEN', icon: Icons.shopping_cart_rounded, height: 66, onTap: onBuy);
      case ShipUnlockKind.pearls:
        return ChunkyButton(label: 'BUY · ${ship.price} PEARLS', icon: Icons.shopping_cart_rounded, height: 66, onTap: onBuy);
      case ShipUnlockKind.boss:
        final s = Career.series[ship.bossSeries - 1];
        return ChunkyButton(
          label: 'WIN IT IN THE CAREER',
          sublabel: 'Beat the boss of ${s.name}',
          tone: ChunkyTone.steel,
          icon: Icons.emoji_events_rounded,
          height: 66,
          onTap: () {},
        );
      case ShipUnlockKind.free:
        return const SizedBox.shrink();
    }
  }
}

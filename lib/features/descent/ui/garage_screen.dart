import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/career_screens.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/ship_model_view.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:material_ui/material_ui.dart';

class GarageScreen extends ConsumerStatefulWidget {
  const GarageScreen({super.key});

  @override
  ConsumerState<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends ConsumerState<GarageScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pc;
  late int _index;
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void initState() {
    super.initState();
    _index = ShipSpec.all.indexWhere(
      (s) => s.id == ref.read(descentProgressProvider).ship,
    );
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
              ScreenHeader(
                title: 'GARAGE',
                trailing: CurrencyBar(progress: p),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          Expanded(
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
                                    offset: Offset(
                                      0,
                                      i == _index
                                          ? math.sin(_bob.value * math.pi * 2) *
                                                6
                                          : 0,
                                    ),
                                    child: child,
                                  ),
                                  child: AnimatedScale(
                                    scale: i == _index ? 1 : 0.72,
                                    duration: const Duration(milliseconds: 220),
                                    child: FittedBox(
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Container(
                                            width: 190,
                                            height: 190,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: RadialGradient(
                                                colors: [
                                                  (s.tintArgb == 0
                                                          ? HUi.teal
                                                          : Color(
                                                              s.tintArgb |
                                                                  0xFF000000,
                                                            ))
                                                      .withValues(alpha: 0.45),
                                                  Colors.transparent,
                                                ],
                                              ),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 320,
                                            height: 220,
                                            child: ShipModelView(
                                              ship: s,
                                              accent: s.tintArgb == 0
                                                  ? HUi.teal
                                                  : Color(
                                                      s.tintArgb | 0xFF000000,
                                                    ),
                                              locked: !have,
                                              spin: i == _index,
                                            ),
                                          ),
                                          if (!have)
                                            const Icon(
                                              Icons.lock_rounded,
                                              color: Colors.white,
                                              size: 50,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          _TierStrip(
                            progress: p,
                            index: _index,
                            onPick: (i) => _pc.animateToPage(
                              i,
                              duration: const Duration(milliseconds: 320),
                              curve: Curves.easeOutCubic,
                            ),
                          ),
                          const SizedBox(height: 6),
                          HLabel('${ship.code}  ·  TIER ${ship.tier}', size: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: HText(ship.name, size: 34, color: HUi.gold),
                                ),
                              ),
                              const SizedBox(width: 10),
                              _ClassMedal(classIndex: cls),
                            ],
                          ),
                          Text(
                            ship.blurb,
                            style: HUi.body(14, color: HUi.mist),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          children: [
                            _SpecialPanel(ship: ship),
                            const SizedBox(height: 14),
                            RibbonPanel(
                              title: 'UPGRADES',
                              titleSize: 20,
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                28,
                                12,
                                12,
                              ),
                              child: Column(
                                children: [
                                  for (final stat in ShipStat.values)
                                    _StatRow(
                                      stat: stat,
                                      rating: ShipLoadout.rating(
                                        ship,
                                        stat,
                                        cls,
                                        levels[stat.index],
                                      ),
                                      level: levels[stat.index],
                                      cost: ShipClass.upgradeCost(
                                        cls,
                                        levels[stat.index],
                                      ),
                                      owned: owned,
                                      onUpgrade: () {
                                        if (ctrl.upgrade(ship.id, stat)) {
                                          HapticFeedback.mediumImpact();
                                          HadalAudioEngine.instance.playSfx(
                                            HadalSfx.pickup,
                                          );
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
                                  label:
                                      'REFORGE → ${ShipClass.names[cls + 1]}',
                                  sublabel:
                                      '${ShipClass.reforgeCost(cls)} Lumen · stats reset, power jumps',
                                  icon: Icons.local_fire_department_rounded,
                                  height: 70,
                                  onTap: () {
                                    if (ctrl.reforge(ship.id)) {
                                      HadalAudioEngine.instance.playSfx(
                                        HadalSfx.stingerWin,
                                      );
                                      _toast(
                                        'HULL REFORGED: ${ShipClass.names[cls + 1]} CLASS',
                                        color: HUi.gold,
                                      );
                                    } else {
                                      _toast('NOT ENOUGH LUMEN');
                                    }
                                  },
                                ),
                              ),
                            if (owned)
                              ChunkyButton(
                                label: selected ? 'SELECTED' : 'SELECT',
                                tone: selected
                                    ? ChunkyTone.teal
                                    : ChunkyTone.gold,
                                icon: selected
                                    ? Icons.check_rounded
                                    : Icons.play_arrow_rounded,
                                height: 66,
                                onTap: () => ctrl.selectShip(ship.id),
                              )
                            else
                              _UnlockButton(
                                ship: ship,
                                onBuy: () {
                                  if (ctrl.buyShip(ship.id)) {
                                    HadalAudioEngine.instance.playSfx(
                                      HadalSfx.stingerWin,
                                    );
                                  } else {
                                    _toast(
                                      ship.unlock == ShipUnlockKind.pearls
                                          ? 'NOT ENOUGH PEARLS'
                                          : 'NOT ENOUGH LUMEN',
                                    );
                                  }
                                },
                              ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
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
    return HPill(
      color: colors[classIndex][1],
      filled: true,
      padding: const EdgeInsets.fromLTRB(12, 4, 14, 4),
      child: Text(
        ShipClass.names[classIndex],
        style: HUi.display(
          14,
          color: classIndex == 0 ? HUi.white : const Color(0xFF1E1404),
        ),
      ),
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
                HLabel(stat.label, size: 11, color: HUi.white),
                const SizedBox(height: 5),
                StatBar(label: '', value: (rating / 1.1).clamp(0.05, 1.0)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (var i = 0; i < ShipClass.maxLevel; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Transform(
                          transform: Matrix4.skewX(-0.35),
                          child: Container(
                            width: 18,
                            height: 5,
                            color: i < level
                                ? HUi.lumen
                                : const Color(0x33FFFFFF),
                          ),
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
                    child: ChunkyButton(
                      label: '$cost',
                      tone: ChunkyTone.teal,
                      height: 46,
                      enabled: owned,
                      leading: Image.asset(
                        'assets/images/lumen_crystal.png',
                        height: 22,
                        cacheHeight: 64,
                      ),
                      onTap: onUpgrade,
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
    return SizedBox(
      height: 46,
      child: HSurface(
        cut: 10,
        accent: HUi.gold,
        child: Center(
          child: Text('MAX', style: HUi.display(20, color: HUi.gold)),
        ),
      ),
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
        return ChunkyButton(
          label: 'BUY · ${ship.price} LUMEN',
          icon: Icons.shopping_cart_rounded,
          height: 66,
          onTap: onBuy,
        );
      case ShipUnlockKind.pearls:
        return ChunkyButton(
          label: 'BUY · ${ship.price} PEARLS',
          icon: Icons.shopping_cart_rounded,
          height: 66,
          onTap: onBuy,
        );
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

/// Tier 1-8 roster strip: owned hulls lit, locked ones dimmed, tap to jump.
class _TierStrip extends StatelessWidget {
  const _TierStrip({required this.progress, required this.index, required this.onPick});
  final DescentProgress progress;
  final int index;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < ShipSpec.all.length; i++)
        GestureDetector(
          onTap: () {
            HUi.tap();
            onPick(i);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 30 : 22,
            height: 22,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              color: progress.ownedShips.contains(ShipSpec.all[i].id)
                  ? HUi.teal.withValues(alpha: i == index ? 0.9 : 0.35)
                  : Colors.white.withValues(alpha: 0.06),
              border: Border.all(
                color: i == index ? HUi.gold : Colors.white.withValues(alpha: 0.18),
                width: i == index ? 2 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: progress.ownedShips.contains(ShipSpec.all[i].id)
                ? Text(
                    '${i + 1}',
                    style: HUi.body(11, color: i == index ? HUi.night : HUi.white),
                  )
                : Icon(Icons.lock_rounded, size: 11, color: Colors.white.withValues(alpha: 0.5)),
          ),
        ),
    ],
  );
}

/// The hull's signature active: what it does and how fast it recharges.
class _SpecialPanel extends StatelessWidget {
  const _SpecialPanel({required this.ship});
  final ShipSpec ship;

  static IconData icon(ShipSpecial s) => switch (s) {
    ShipSpecial.magWinch => Icons.phishing_rounded,
    ShipSpecial.acousticGhost => Icons.visibility_off_rounded,
    ShipSpecial.flakCurtain => Icons.grain_rounded,
    ShipSpecial.sonarConcussion => Icons.wifi_tethering_rounded,
    ShipSpecial.shkvalSalvo => Icons.rocket_launch_rounded,
    ShipSpecial.zeroDragWarp => Icons.bolt_rounded,
    ShipSpecial.empMaelstrom => Icons.electric_bolt_rounded,
    ShipSpecial.vortexCharge => Icons.cyclone_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final sp = ship.special;
    return RibbonPanel(
      title: 'SIGNATURE SPECIAL',
      titleSize: 18,
      tone: ChunkyTone.gold,
      padding: const EdgeInsets.fromLTRB(12, 26, 12, 12),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: HUi.gold.withValues(alpha: 0.14),
              border: Border.all(color: HUi.gold.withValues(alpha: 0.7), width: 1.5),
            ),
            child: Icon(icon(sp), color: HUi.gold, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HText(sp.name, size: 16, color: HUi.gold, align: TextAlign.left),
                const SizedBox(height: 2),
                Text(sp.text, style: HUi.body(12, color: HUi.mist)),
                const SizedBox(height: 4),
                HLabel('RECHARGE ${sp.cooldown.toStringAsFixed(0)} S', size: 9, color: HUi.teal),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

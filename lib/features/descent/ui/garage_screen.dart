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
    _pc = PageController(initialPage: _index);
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

    void go(int d) {
      final n = (_index + d).clamp(0, ShipSpec.all.length - 1);
      if (n == _index) return;
      _pc.animateToPage(
        n,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }

    final accent = ship.tintArgb == 0
        ? HUi.teal
        : Color(ship.tintArgb | 0xFF000000);

    Widget action;
    if (owned) {
      final select = ChunkyButton(
        label: selected ? 'IN USE' : 'SELECT',
        tone: selected ? ChunkyTone.steel : ChunkyTone.gold,
        icon: selected ? Icons.check_rounded : Icons.play_arrow_rounded,
        height: 50,
        onTap: () {
          if (!selected) ctrl.selectShip(ship.id);
        },
      );
      action = ctrl.canReforge(ship.id)
          ? Row(
              children: [
                Expanded(
                  flex: 6,
                  child: ChunkyButton(
                    label: 'REFORGE · ${ShipClass.names[cls + 1]}',
                    sublabel:
                        '${ShipClass.reforgeCost(cls)} Lumen · resets upgrades',
                    tone: ChunkyTone.teal,
                    icon: Icons.local_fire_department_rounded,
                    height: 50,
                    onTap: () {
                      if (ctrl.reforge(ship.id)) {
                        HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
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
                const SizedBox(width: 10),
                Expanded(flex: 4, child: select),
              ],
            )
          : select;
    } else {
      action = _UnlockButton(
        ship: ship,
        onBuy: () {
          if (ctrl.buyShip(ship.id)) {
            HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
          } else {
            _toast(
              ship.unlock == ShipUnlockKind.pearls
                  ? 'NOT ENOUGH PEARLS'
                  : 'NOT ENOUGH LUMEN',
            );
          }
        },
      );
    }

    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'GARAGE',
                subtitle:
                    '${ShipSpec.all.length} hulls  ·  upgrade, reforge, race',
                trailing: CurrencyBar(progress: p),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ---------------------------------------- showcase
                      Expanded(
                        flex: 11,
                        child: Column(
                          children: [
                            Expanded(
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Turntable floor glow.
                                  Positioned(
                                    bottom: 8,
                                    child: Container(
                                      width: 260,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          200,
                                        ),
                                        gradient: RadialGradient(
                                          colors: [
                                            accent.withValues(alpha: 0.30),
                                            accent.withValues(alpha: 0),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  PageView.builder(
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
                                        builder: (_, child) =>
                                            Transform.translate(
                                              offset: Offset(
                                                0,
                                                math.sin(
                                                      _bob.value * math.pi * 2,
                                                    ) *
                                                    5,
                                              ),
                                              child: child,
                                            ),
                                        child: FittedBox(
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              SizedBox(
                                                width: 340,
                                                height: 220,
                                                child: ShipModelView(
                                                  ship: s,
                                                  accent: s.tintArgb == 0
                                                      ? HUi.teal
                                                      : Color(
                                                          s.tintArgb |
                                                              0xFF000000,
                                                        ),
                                                  locked: !have,
                                                  spin: i == _index,
                                                ),
                                              ),
                                              if (!have)
                                                const Icon(
                                                  Icons.lock_outline_rounded,
                                                  color: HUi.white,
                                                  size: 40,
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  Positioned(
                                    left: 0,
                                    child: _Chevron(
                                      icon: Icons.chevron_left_rounded,
                                      enabled: _index > 0,
                                      onTap: () => go(-1),
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    child: _Chevron(
                                      icon: Icons.chevron_right_rounded,
                                      enabled: _index < ShipSpec.all.length - 1,
                                      onTap: () => go(1),
                                    ),
                                  ),
                                ],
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
                            const SizedBox(height: 10),
                            HLabel(
                              '${ship.code}  ·  TIER ${ship.tier}',
                              size: 9.5,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: HText(
                                      ship.name,
                                      size: 26,
                                      color: HUi.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _ClassMedal(classIndex: cls),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ship.blurb,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: HUi.body(
                                12,
                                color: HUi.mist,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      // ---------------------------------------- spec sheet
                      Expanded(
                        flex: 10,
                        child: HSurface(
                          cut: 14,
                          accent: HUi.rim,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _SpecialPanel(ship: ship),
                              const _Hairline(),
                              Row(
                                children: [
                                  const HLabel('PERFORMANCE', size: 9.5),
                                  const Spacer(),
                                  if (!owned)
                                    HLabel(
                                      'LOCKED',
                                      size: 9.5,
                                      color: HUi.coral,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              for (final stat in ShipStat.values)
                                Expanded(
                                  child: _StatRow(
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
                                ),
                              const SizedBox(height: 10),
                              action,
                            ],
                          ),
                        ),
                      ),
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

class _Hairline extends StatelessWidget {
  const _Hairline();
  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: const EdgeInsets.symmetric(vertical: 10),
    color: const Color(0x17FFFFFF),
  );
}

class _Chevron extends StatelessWidget {
  const _Chevron({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 180),
    opacity: enabled ? 1 : 0.0,
    child: IgnorePointer(
      ignoring: !enabled,
      child: HIconButton(icon: icon, size: 38, onTap: onTap),
    ),
  );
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
    return Row(
      children: [
        Icon(_icon, color: HUi.teal.withValues(alpha: 0.9), size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HLabel(stat.label, size: 9.5, color: HUi.white),
                  const Spacer(),
                  for (var i = 0; i < ShipClass.maxLevel; i++)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(left: 3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < level ? HUi.lumen : const Color(0x26FFFFFF),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              _SlimBar(value: (rating / 1.1).clamp(0.05, 1.0)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 92,
          child: maxed
              ? const _MaxPill()
              : ChunkyButton(
                  label: '$cost',
                  tone: ChunkyTone.steel,
                  height: 36,
                  fontSize: 14,
                  enabled: owned,
                  leading: Image.asset(
                    'assets/images/lumen_crystal.png',
                    height: 16,
                    cacheHeight: 48,
                  ),
                  onTap: onUpgrade,
                ),
        ),
      ],
    );
  }
}

class _SlimBar extends StatelessWidget {
  const _SlimBar({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 4,
    child: LayoutBuilder(
      builder: (_, c) {
        const n = 16;
        final w = (c.maxWidth - (n - 1) * 2) / n;
        return Row(
          children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Container(
                width: w,
                color: (i + 0.5) / n <= value
                    ? Color.lerp(HUi.teal, HUi.white, i / n * 0.6)
                    : const Color(0x1AFFFFFF),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _MaxPill extends StatelessWidget {
  const _MaxPill();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Center(
        child: Text(
          'MAXED',
          style: HUi.body(11, color: HUi.gold).copyWith(letterSpacing: 2.4),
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
          height: 50,
          onTap: onBuy,
        );
      case ShipUnlockKind.pearls:
        return ChunkyButton(
          label: 'BUY · ${ship.price} PEARLS',
          icon: Icons.shopping_cart_rounded,
          height: 50,
          onTap: onBuy,
        );
      case ShipUnlockKind.boss:
        final s = Career.series[ship.bossSeries - 1];
        return ChunkyButton(
          label: 'WIN IT IN THE CAREER',
          sublabel: 'Beat the boss of ${s.name}',
          tone: ChunkyTone.steel,
          icon: Icons.emoji_events_rounded,
          height: 50,
          onTap: () {},
        );
      case ShipUnlockKind.free:
        return const SizedBox.shrink();
    }
  }
}

/// Tier 1-8 roster strip: owned hulls lit, locked ones dimmed, tap to jump.
class _TierStrip extends StatelessWidget {
  const _TierStrip({
    required this.progress,
    required this.index,
    required this.onPick,
  });
  final DescentProgress progress;
  final int index;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < ShipSpec.all.length; i++)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HUi.tap();
            onPick(i);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 30 : 22,
            height: 20,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: i == index
                  ? HUi.gold
                  : progress.ownedShips.contains(ShipSpec.all[i].id)
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.03),
              border: Border.all(
                color: i == index
                    ? HUi.gold
                    : Colors.white.withValues(alpha: 0.14),
              ),
            ),
            alignment: Alignment.center,
            child: progress.ownedShips.contains(ShipSpec.all[i].id)
                ? Text(
                    '${i + 1}',
                    style: HUi.body(
                      10.5,
                      color: i == index ? HUi.night : HUi.white,
                    ),
                  )
                : Icon(
                    Icons.lock_rounded,
                    size: 11,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: HUi.gold.withValues(alpha: 0.10),
            border: Border.all(color: HUi.gold.withValues(alpha: 0.55)),
          ),
          child: Icon(icon(sp), color: HUi.gold, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const HLabel('SIGNATURE', size: 9),
                  const Spacer(),
                  HLabel(
                    'RECHARGE ${sp.cooldown.toStringAsFixed(0)}S',
                    size: 9,
                    color: HUi.teal,
                  ),
                ],
              ),
              const SizedBox(height: 3),
              HText(
                sp.name,
                size: 15,
                color: HUi.gold,
                align: TextAlign.left,
                maxLines: 1,
              ),
              const SizedBox(height: 3),
              Text(
                sp.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: HUi.body(11.5, color: HUi.mist, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

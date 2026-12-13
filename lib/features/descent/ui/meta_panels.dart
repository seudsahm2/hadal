import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/career_screens.dart';
import 'package:hadal/features/descent/ui/descent_ui_kit.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/monetization/iap/revenuecat_service.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Premium currency icon (no painted art yet: rendered pearl).
class PearlIcon extends StatelessWidget {
  const PearlIcon({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.35, -0.4),
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFF3D9FF),
            Color(0xFFB58BE8),
            Color(0xFF6B47A8),
          ],
          stops: [0.0, 0.25, 0.7, 1.0],
        ),
        boxShadow: [
          BoxShadow(color: const Color(0x99D7B2FF), blurRadius: size * 0.4),
        ],
      ),
    );
  }
}

class CurrencyBar extends StatelessWidget {
  const CurrencyBar({super.key, required this.progress});
  final DescentProgress progress;

  @override
  Widget build(BuildContext context) {
    Widget pill(Widget icon, String v) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: HPill(
        padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 6),
            Text(v, style: HUi.display(15)),
          ],
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        pill(
          Image.asset(
            'assets/images/lumen_crystal.png',
            height: 22,
            cacheHeight: 64,
          ),
          '${progress.lumen}',
        ),
        pill(const PearlIcon(size: 20), '${progress.pearls}'),
      ],
    );
  }
}

Future<void> showPanel(BuildContext context, Widget child) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xCC000000),
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: SingleChildScrollView(child: child),
        ),
      ),
    ),
  );
}

class _CloseX extends StatelessWidget {
  const _CloseX();

  @override
  Widget build(BuildContext context) {
    return HIconButton(
      icon: Icons.close_rounded,
      danger: true,
      size: 42,
      onTap: () => Navigator.of(context).pop(),
    );
  }
}

Widget _closable(Widget panel) => Stack(
  clipBehavior: Clip.none,
  children: [
    panel,
    const Positioned(right: 10, top: 10, child: _CloseX()),
  ],
);

// ------------------------------------------------------------ achievements

class AchievementsPanel extends ConsumerWidget {
  const AchievementsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    return _closable(
      RibbonPanel(
        title: 'ACHIEVEMENTS ${p.achievementsDone}/${Achievement.all.length}',
        titleSize: 22,
        padding: const EdgeInsets.fromLTRB(10, 32, 10, 10),
        child: SizedBox(
          height: (MediaQuery.of(context).size.height * 0.62).clamp(
            180.0,
            520.0,
          ),
          child: ListView(
            children: [
              for (final a in Achievement.all) _AchievementRow(a: a, p: p),
            ],
          ),
        ),
      ),
    );
  }
}

class _AchievementRow extends ConsumerWidget {
  const _AchievementRow({required this.a, required this.p});
  final Achievement a;
  final DescentProgress p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = p.stat(a.stat);
    final done = v >= a.target;
    final claimed = p.claimed.contains(a.id);
    final k = (v / a.target).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: HSurface(
        cut: 12,
        accent: done ? HUi.gold : HUi.rim,
        dim: !done && k == 0,
        selected: done && !claimed,
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Column(
                children: [
                  Icon(
                    Icons.emoji_events_rounded,
                    size: 38,
                    color: done ? HUi.gold : const Color(0xFF5A7A98),
                    shadows: done
                        ? const [
                            Shadow(color: Color(0xCCFF9A1F), blurRadius: 14),
                          ]
                        : null,
                  ),
                  if (!done)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: SizedBox(
                        width: 40,
                        height: 4,
                        child: LinearProgressIndicator(
                          value: k,
                          backgroundColor: const Color(0x22FFFFFF),
                          valueColor: const AlwaysStoppedAnimation(HUi.rim),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HText(a.title, size: 18, align: TextAlign.left),
                  Text(a.text, style: HUi.body(13, color: HUi.mist)),
                ],
              ),
            ),
            if (done && !claimed)
              GestureDetector(
                onTap: () {
                  final got = ref
                      .read(descentProgressProvider.notifier)
                      .claimAchievement(a.id);
                  if (got > 0) {
                    HapticFeedback.mediumImpact();
                    HadalAudioEngine.instance.playSfx(HadalSfx.pickup);
                  }
                },
                child: HPill(
                  color: HUi.lumen,
                  filled: true,
                  padding: const EdgeInsets.fromLTRB(12, 7, 14, 7),
                  child: Row(
                    children: [
                      Text(
                        'CLAIM ',
                        style: HUi.display(14, color: const Color(0xFF032A1C)),
                      ),
                      Text(
                        '${a.pearls}',
                        style: HUi.display(16, color: const Color(0xFF032A1C)),
                      ),
                      const SizedBox(width: 2),
                      const PearlIcon(size: 18),
                    ],
                  ),
                ),
              )
            else
              Opacity(
                opacity: claimed ? 0.5 : 1,
                child: Row(
                  children: [
                    HText('${a.pearls}', size: 16),
                    const SizedBox(width: 3),
                    const PearlIcon(size: 20),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- stats

class StatsPanel extends ConsumerWidget {
  const StatsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final rows = <(String, String)>[
      ('Races Finished', '${p.stat('races')}'),
      ('Races Won', '${p.stat('wins')}'),
      ('Career Stars', '${p.totalStars}/${Career.maxStars}'),
      ('Weapon Hits', '${p.stat('hits')}'),
      ('Crystals Grazed', '${p.stat('grazes')}'),
      (
        'Total Depth Dived',
        '${(p.stat('metres') / 1000).toStringAsFixed(1)} km',
      ),
      ('Specials Used', '${p.stat('specials')}'),
      ('Achievements', '${p.achievementsDone}/${Achievement.all.length}'),
      ('Ships Owned', '${p.ownedShips.length}/${ShipSpec.all.length}'),
      ('Signals Decoded', '${p.fragments}/18'),
    ];
    return _closable(
      RibbonPanel(
        title: 'COMPLETION ${p.completion.toStringAsFixed(0)}%',
        titleSize: 22,
        padding: const EdgeInsets.fromLTRB(16, 34, 16, 16),
        child: Wrap(
          spacing: 28,
          children: [
            for (final (k, v) in rows)
              SizedBox(
                width: 280,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: HText(k, size: 17, align: TextAlign.left),
                      ),
                      HText(v, size: 17, color: HUi.gold),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- gift

class GiftPanel extends ConsumerStatefulWidget {
  const GiftPanel({super.key});

  @override
  ConsumerState<GiftPanel> createState() => _GiftPanelState();
}

class _GiftPanelState extends ConsumerState<GiftPanel> {
  GiftReward? _got;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final available = p.giftAvailable(todayKey());
    final day = available ? (p.giftStreak % 7) : ((p.giftStreak - 1) % 7);
    return _closable(
      RibbonPanel(
        title: 'DAILY DIVE GIFT',
        tone: ChunkyTone.gold,
        titleSize: 22,
        padding: const EdgeInsets.fromLTRB(12, 34, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Come back every day — the gifts grow.',
              style: HUi.body(14, color: HUi.mist),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < 7; i++)
                  SizedBox(
                    width: 78,
                    child: HSurface(
                      cut: 10,
                      accent: i == day
                          ? HUi.gold
                          : (i < day ? HUi.lumen : HUi.rim),
                      selected: i == day && available,
                      dim: i > day,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Column(
                        children: [
                          HLabel(
                            'DAY ${i + 1}',
                            size: 10,
                            color: i == day ? HUi.gold : HUi.mist,
                          ),
                          const SizedBox(height: 4),
                          if (DescentProgressController.giftTable[i].$1 >
                              0) ...[
                            Image.asset(
                              'assets/images/lumen_crystal.png',
                              height: 24,
                              cacheHeight: 64,
                            ),
                            HText(
                              '${DescentProgressController.giftTable[i].$1}',
                              size: 14,
                            ),
                          ],
                          if (DescentProgressController.giftTable[i].$2 >
                              0) ...[
                            const PearlIcon(size: 20),
                            HText(
                              '${DescentProgressController.giftTable[i].$2}',
                              size: 14,
                            ),
                          ],
                          if (i < day || (!available && i == day))
                            const Icon(
                              Icons.check_circle_rounded,
                              color: HUi.lumen,
                              size: 18,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_got != null)
              HText(
                'DAY ${_got!.day}: +${_got!.lumen > 0 ? '${_got!.lumen} LUMEN' : ''}${_got!.lumen > 0 && _got!.pearls > 0 ? ' & ' : ''}${_got!.pearls > 0 ? '${_got!.pearls} PEARLS' : ''}',
                size: 18,
                color: HUi.gold,
              )
            else
              ChunkyButton(
                label: available ? 'CLAIM GIFT' : 'COME BACK TOMORROW',
                icon: available
                    ? Icons.card_giftcard_rounded
                    : Icons.schedule_rounded,
                tone: available ? ChunkyTone.gold : ChunkyTone.steel,
                height: 62,
                enabled: available,
                onTap: () {
                  final g = ref
                      .read(descentProgressProvider.notifier)
                      .claimGift();
                  if (g != null) {
                    HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
                    setState(() => _got = g);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- store

class _Pack {
  const _Pack(this.id, this.amount, this.price, {this.pearls = true, this.tag});
  final String id;
  final int amount;
  final String price;
  final bool pearls;
  final String? tag;
}

class StorePanel extends ConsumerStatefulWidget {
  const StorePanel({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<StorePanel> createState() => _StorePanelState();
}

class _StorePanelState extends ConsumerState<StorePanel> {
  late int _tab = widget.initialTab;
  bool _busy = false;

  static const _pearlPacks = [
    _Pack('hadal_pearls_80', 80, r'$0.99'),
    _Pack('hadal_pearls_250', 250, r'$2.99', tag: 'MOST POPULAR'),
    _Pack('hadal_pearls_700', 700, r'$6.99'),
    _Pack('hadal_pearls_1600', 1600, r'$14.99', tag: 'BEST VALUE'),
  ];
  static const _lumenPacks = [
    _Pack('hadal_lumen_5k', 5000, r'$0.99', pearls: false),
    _Pack(
      'hadal_lumen_15k',
      15000,
      r'$2.99',
      pearls: false,
      tag: 'MOST POPULAR',
    ),
    _Pack('hadal_lumen_40k', 40000, r'$6.99', pearls: false),
    _Pack(
      'hadal_lumen_100k',
      100000,
      r'$14.99',
      pearls: false,
      tag: 'BEST VALUE',
    ),
  ];

  Future<void> _buy(String id, void Function() grant) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await RevenueCatService.instance.purchase(id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      grant();
      HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Store unavailable right now. Please try again later.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ref.read(descentProgressProvider.notifier);
    final noAds = ref.watch(
      playerProfileProvider.select((p) => p.hasNoAdsLicense),
    );
    Widget tab(int i, Widget icon) => GestureDetector(
      onTap: () {
        HUi.tap();
        setState(() => _tab = i);
      },
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: SizedBox(
          width: 96,
          height: 56,
          child: HSurface(
            cut: 10,
            selected: _tab == i,
            dim: _tab != i,
            accent: _tab == i ? HUi.gold : HUi.rim,
            child: Center(child: icon),
          ),
        ),
      ),
    );

    Widget body;
    if (_tab == 0) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HText('GO PREMIUM', size: 32, color: HUi.gold),
          const SizedBox(height: 8),
          Text(
            'No more ads, ever. Plus 300 Pearls to start your fleet.',
            textAlign: TextAlign.center,
            style: HUi.body(16),
          ),
          const SizedBox(height: 8),
          const Icon(
            Icons.workspace_premium_rounded,
            size: 84,
            color: HUi.gold,
            shadows: [Shadow(color: Color(0xCCFF9A1F), blurRadius: 30)],
          ),
          const SizedBox(height: 8),
          ChunkyButton(
            label: noAds ? 'PREMIUM ACTIVE' : r'BUY  $4.99',
            tone: noAds ? ChunkyTone.teal : ChunkyTone.gold,
            enabled: !noAds && !_busy,
            height: 64,
            onTap: () => _buy(GameConstants.iapNoAdsLicense, () {
              ref
                  .read(playerProfileProvider.notifier)
                  .applyPurchasedProduct(GameConstants.iapNoAdsLicense);
              ctrl.grantPearls(300);
            }),
          ),
        ],
      );
    } else {
      final packs = _tab == 1 ? _pearlPacks : _lumenPacks;
      body = GridView.count(
        shrinkWrap: true,
        crossAxisCount: 4,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final pk in packs)
            GestureDetector(
              onTap: () => _buy(
                pk.id,
                () => pk.pearls
                    ? ctrl.grantPearls(pk.amount)
                    : ctrl.grantLumen(pk.amount),
              ),
              child: HSurface(
                cut: 14,
                accent: pk.tag == 'BEST VALUE'
                    ? HUi.gold
                    : (pk.tag != null ? HUi.violet : HUi.rim),
                selected: pk.tag == 'BEST VALUE',
                child: Stack(
                  children: [
                    Column(
                      children: [
                        const SizedBox(height: 14),
                        Expanded(
                          child: pk.pearls
                              ? Wrap(
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < (packs.indexOf(pk) + 1) * 2;
                                      i++
                                    )
                                      const PearlIcon(size: 26),
                                  ],
                                )
                              : Image.asset(
                                  'assets/images/lumen_crystal.png',
                                  cacheHeight: 200,
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                          child: Column(
                            children: [
                              Text(
                                pk.amount >= 1000
                                    ? '${(pk.amount / 1000).toStringAsFixed(0)}K'
                                    : '${pk.amount}',
                                style: HUi.display(24),
                              ),
                              const SizedBox(height: 6),
                              HPill(
                                color: HUi.lumen,
                                filled: true,
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  5,
                                  16,
                                  5,
                                ),
                                child: Text(
                                  pk.price,
                                  style: HUi.display(
                                    16,
                                    color: const Color(0xFF032A1C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (pk.tag != null)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: HPill(
                          color: pk.tag == 'BEST VALUE'
                              ? HUi.goldDeep
                              : HUi.violet,
                          filled: true,
                          padding: const EdgeInsets.fromLTRB(8, 2, 10, 2),
                          child: Text(pk.tag!, style: HUi.display(9)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    return _closable(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Row(
              children: [
                tab(
                  0,
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: HUi.gold,
                    size: 40,
                  ),
                ),
                tab(1, const PearlIcon(size: 36)),
                tab(
                  2,
                  Image.asset(
                    'assets/images/lumen_crystal.png',
                    height: 42,
                    cacheHeight: 120,
                  ),
                ),
              ],
            ),
          ),
          HSurface(
            cut: 22,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: body,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- arsenal

/// Power-up guide (v3 power-ups are pickup-only: no shop). What each does,
/// how to beat it, and where in the pack it tends to drop.
class PowerUpGuideScreen extends ConsumerWidget {
  const PowerUpGuideScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'POWER-UPS',
                trailing: CurrencyBar(progress: p),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Grab orbs on the track. The further back you are, the stronger the pick-up. Tap one to learn it.',
                  textAlign: TextAlign.center,
                  style: HUi.body(14, color: HUi.mist),
                ),
              ),
              Expanded(
                child: GridView.count(
                  padding: const EdgeInsets.all(18),
                  crossAxisCount: 4,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.82,
                  children: [for (final w in PowerUp.values) _PowerUpTile(w: w)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _counterOf(PowerUp w) => switch (w) {
  PowerUp.apexTrident => 'Barrel-roll through it, or raise a Force Aegis.',
  PowerUp.stingerSwarm => 'Weave behind cover, roll, or go Acoustic Ghost.',
  PowerUp.helixNova => 'Climb out of the blast or Slipwarp away.',
  PowerUp.forceAegis => 'Strip it with flak or an EMP before you strike.',
  PowerUp.anchorVortex => 'Boost straight through, or Zero-Drag Warp.',
  PowerUp.slipwarpSurge => 'No counter. Stay close so the jump buys less.',
  PowerUp.sonarDisruptor => 'Follow the glowing floor; Varga shrugs it off.',
  PowerUp.pulsenetHook => 'Force Aegis, or a late barrel roll.',
};

String _whenOf(PowerUp w) {
  final row = [for (final r in PowerUpTuning.odds) r[w.index]];
  var best = 0;
  for (var i = 1; i < row.length; i++) {
    if (row[i] > row[best]) best = i;
  }
  return 'Most common in ${const ['1st', '2nd', '3rd', '4th'][best]} place (${row[best]}%)';
}

class _PowerUpTile extends StatelessWidget {
  const _PowerUpTile({required this.w});
  final PowerUp w;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HUi.tap();
        showPanel(context, _PowerUpInfo(w: w));
      },
      child: Column(
        children: [
          SizedBox(
            width: 108,
            height: 96,
            child: HSurface(
              cut: 16,
              accent: ItemIcon.colorOf(w),
              padding: const EdgeInsets.all(14),
              child: Center(child: ItemIcon(w, size: 60)),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            w.label,
            textAlign: TextAlign.center,
            style: HUi.body(12, weight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class _PowerUpInfo extends StatelessWidget {
  const _PowerUpInfo({required this.w});
  final PowerUp w;

  @override
  Widget build(BuildContext context) {
    return _closable(
      RibbonPanel(
        title: w.label,
        titleSize: 20,
        padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 96, child: ItemIcon(w, size: 96)),
            const SizedBox(height: 8),
            HLabel(w.role.name.toUpperCase(), size: 11, color: ItemIcon.colorOf(w)),
            const SizedBox(height: 6),
            Text(w.hint, textAlign: TextAlign.center, style: HUi.body(17)),
            const SizedBox(height: 10),
            Text(
              'COUNTER: ${_counterOf(w)}',
              textAlign: TextAlign.center,
              style: HUi.body(13, color: HUi.mist),
            ),
            const SizedBox(height: 6),
            Text(
              _whenOf(w),
              textAlign: TextAlign.center,
              style: HUi.body(12, color: HUi.teal),
            ),
          ],
        ),
      ),
    );
  }
}

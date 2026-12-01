import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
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
          colors: [Color(0xFFFFFFFF), Color(0xFFF3D9FF), Color(0xFFB58BE8), Color(0xFF6B47A8)],
          stops: [0.0, 0.25, 0.7, 1.0],
        ),
        boxShadow: [BoxShadow(color: const Color(0x99D7B2FF), blurRadius: size * 0.4)],
      ),
    );
  }
}

class CurrencyBar extends StatelessWidget {
  const CurrencyBar({super.key, required this.progress});
  final DescentProgress progress;

  @override
  Widget build(BuildContext context) {
    Widget pill(Widget icon, String v) => Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
      decoration: BoxDecoration(
        color: const Color(0xCC041A2C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: HUi.rim, width: 1.5),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(width: 4), HText(v, size: 15, strokeWidth: 2.5)]),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        pill(Image.asset('assets/images/lumen_crystal.png', height: 22, cacheHeight: 64), '${progress.lumen}'),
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 40),
      child: child,
    ),
  );
}

class _CloseX extends StatelessWidget {
  const _CloseX();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HUi.tap();
        Navigator.of(context).pop();
      },
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [HUi.coral, HUi.coralDeep]),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: HUi.coralLip, offset: Offset(0, 4))],
        ),
        child: const Icon(Icons.close_rounded, color: Colors.white, size: 30),
      ),
    );
  }
}

Widget _closable(Widget panel) => Stack(
  clipBehavior: Clip.none,
  children: [panel, const Positioned(right: -6, top: 22, child: _CloseX())],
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
          height: 520,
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
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: done ? const Color(0x44FFD25A) : const Color(0x66041A2C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: done ? HUi.gold : const Color(0x446FE3FF), width: done ? 2 : 1),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Column(
              children: [
                Icon(Icons.emoji_events_rounded, size: 40, color: done ? HUi.gold : const Color(0xFF6E8CA8), shadows: const [Shadow(color: Color(0x88000000), offset: Offset(0, 2))]),
                if (!done) Text('${(k * 100).round()}%', style: HUi.body(12, weight: FontWeight.w900)),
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
                final got = ref.read(descentProgressProvider.notifier).claimAchievement(a.id);
                if (got > 0) {
                  HapticFeedback.mediumImpact();
                  HadalAudioEngine.instance.playSfx(HadalSfx.pickup);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5BE38E), Color(0xFF1FA85A)]),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: Color(0xFF0E5E31), offset: Offset(0, 3))],
                ),
                child: Row(children: [const HText('CLAIM ', size: 14, stroke: Color(0xFF0B4424)), HText('${a.pearls}', size: 16, stroke: const Color(0xFF0B4424)), const SizedBox(width: 2), const PearlIcon(size: 18)]),
              ),
            )
          else
            Opacity(
              opacity: claimed ? 0.5 : 1,
              child: Row(children: [HText('${a.pearls}', size: 16), const SizedBox(width: 3), const PearlIcon(size: 20)]),
            ),
        ],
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
      ('Total Depth Dived', '${(p.stat('metres') / 1000).toStringAsFixed(1)} km'),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (k, v) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [Expanded(child: HText(k, size: 18, align: TextAlign.left)), HText(v, size: 18, color: HUi.gold)]),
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
            Text('Come back every day — the gifts grow.', style: HUi.body(14, color: HUi.mist)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < 7; i++)
                  Container(
                    width: 74,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: i == day ? const Color(0x66FFD25A) : const Color(0x66041A2C),
                      border: Border.all(color: i == day ? HUi.gold : const Color(0x446FE3FF), width: i == day ? 2.5 : 1),
                    ),
                    child: Column(
                      children: [
                        Text('DAY ${i + 1}', style: HUi.body(11, weight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        if (DescentProgressController.giftTable[i].$1 > 0) ...[
                          Image.asset('assets/images/lumen_crystal.png', height: 24, cacheHeight: 64),
                          HText('${DescentProgressController.giftTable[i].$1}', size: 14),
                        ],
                        if (DescentProgressController.giftTable[i].$2 > 0) ...[
                          const PearlIcon(size: 20),
                          HText('${DescentProgressController.giftTable[i].$2}', size: 14),
                        ],
                        if (i < day || (!available && i == day)) const Icon(Icons.check_circle_rounded, color: HUi.lumen, size: 18),
                      ],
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
                icon: available ? Icons.card_giftcard_rounded : Icons.schedule_rounded,
                tone: available ? ChunkyTone.gold : ChunkyTone.steel,
                height: 62,
                enabled: available,
                onTap: () {
                  final g = ref.read(descentProgressProvider.notifier).claimGift();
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
    _Pack('hadal_lumen_15k', 15000, r'$2.99', pearls: false, tag: 'MOST POPULAR'),
    _Pack('hadal_lumen_40k', 40000, r'$6.99', pearls: false),
    _Pack('hadal_lumen_100k', 100000, r'$14.99', pearls: false, tag: 'BEST VALUE'),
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
        const SnackBar(content: Text('Store unavailable right now. Please try again later.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ref.read(descentProgressProvider.notifier);
    final noAds = ref.watch(playerProfileProvider.select((p) => p.hasNoAdsLicense));
    Widget tab(int i, Widget icon) => GestureDetector(
      onTap: () {
        HUi.tap();
        setState(() => _tab = i);
      },
      child: Container(
        width: 84,
        height: 64,
        margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          color: _tab == i ? const Color(0xFF105A87) : const Color(0xFF0A3557),
          border: Border.all(color: _tab == i ? HUi.rim : const Color(0x666FE3FF), width: 2.5),
        ),
        child: Center(child: icon),
      ),
    );

    Widget body;
    if (_tab == 0) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HText('GO PREMIUM', size: 32, color: HUi.gold),
          const SizedBox(height: 8),
          Text('No more ads, ever. Plus 300 Pearls to start your fleet.', textAlign: TextAlign.center, style: HUi.body(16)),
          const SizedBox(height: 14),
          const Icon(Icons.workspace_premium_rounded, size: 110, color: HUi.gold, shadows: [Shadow(color: HUi.goldLip, offset: Offset(0, 5))]),
          const SizedBox(height: 14),
          ChunkyButton(
            label: noAds ? 'PREMIUM ACTIVE' : r'BUY  $4.99',
            tone: noAds ? ChunkyTone.teal : ChunkyTone.gold,
            enabled: !noAds && !_busy,
            height: 64,
            onTap: () => _buy(GameConstants.iapNoAdsLicense, () {
              ref.read(playerProfileProvider.notifier).applyPurchasedProduct(GameConstants.iapNoAdsLicense);
              ctrl.grantPearls(300);
            }),
          ),
        ],
      );
    } else {
      final packs = _tab == 1 ? _pearlPacks : _lumenPacks;
      body = GridView.count(
        shrinkWrap: true,
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final pk in packs)
            GestureDetector(
              onTap: () => _buy(pk.id, () => pk.pearls ? ctrl.grantPearls(pk.amount) : ctrl.grantLumen(pk.amount)),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: const Color(0x66041A2C),
                  border: Border.all(color: const Color(0x666FE3FF), width: 2),
                ),
                child: Stack(
                  children: [
                    Column(
                      children: [
                        const SizedBox(height: 14),
                        Expanded(
                          child: pk.pearls
                              ? Wrap(alignment: WrapAlignment.center, children: [for (var i = 0; i < (packs.indexOf(pk) + 1) * 2; i++) const PearlIcon(size: 26)])
                              : Image.asset('assets/images/lumen_crystal.png', cacheHeight: 200),
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5BE38E), Color(0xFF1FA85A)]),
                          ),
                          child: Column(
                            children: [
                              HText('${pk.amount}', size: 20, stroke: const Color(0xFF0B4424)),
                              HText(pk.price, size: 18, stroke: const Color(0xFF0B4424)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (pk.tag != null)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: HUi.coralDeep, borderRadius: BorderRadius.circular(8)),
                          child: Text(pk.tag!, style: HUi.body(9, weight: FontWeight.w900)),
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
                tab(0, const Icon(Icons.workspace_premium_rounded, color: HUi.gold, size: 40)),
                tab(1, const PearlIcon(size: 36)),
                tab(2, Image.asset('assets/images/lumen_crystal.png', height: 42, cacheHeight: 120)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF2105A87), Color(0xF2072640)]),
              border: Border.all(color: HUi.rim, width: 3),
            ),
            child: body,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- arsenal

class ArsenalScreen extends ConsumerWidget {
  const ArsenalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(title: 'ARSENAL', trailing: CurrencyBar(progress: p)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text('Supply caches only give you weapons you\'ve unlocked. Tap one to learn it.',
                    textAlign: TextAlign.center, style: HUi.body(14, color: HUi.mist)),
              ),
              Expanded(
                child: GridView.count(
                  padding: const EdgeInsets.all(18),
                  crossAxisCount: 3,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78,
                  children: [
                    for (final w in WeaponType.values) _WeaponTile(w: w, owned: p.weapons.contains(w)),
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

class _WeaponTile extends ConsumerWidget {
  const _WeaponTile({required this.w, required this.owned});
  final WeaponType w;
  final bool owned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (pearls, price) = Arsenal.price(w);
    return GestureDetector(
      onTap: () {
        HUi.tap();
        showPanel(context, _WeaponInfo(w: w));
      },
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFF2A8BC4), HUi.ocean, HUi.oceanDeep]),
                  border: Border.all(color: owned ? HUi.rim : const Color(0x556FE3FF), width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 8, offset: Offset(0, 4))],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Opacity(opacity: owned ? 1 : 0.45, child: ItemIcon(w, size: 64)),
                ),
              ),
              if (!owned)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: -6,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: HUi.coralDeep,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HText('$price', size: 14, stroke: HUi.coralLip),
                          const SizedBox(width: 3),
                          if (pearls) const PearlIcon(size: 14) else Image.asset('assets/images/lumen_crystal.png', height: 16, cacheHeight: 48),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(w.label, textAlign: TextAlign.center, style: HUi.body(12, weight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _WeaponInfo extends ConsumerWidget {
  const _WeaponInfo({required this.w});
  final WeaponType w;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final owned = p.weapons.contains(w);
    final (pearls, price) = Arsenal.price(w);
    return _closable(
      RibbonPanel(
        title: w.label,
        titleSize: 20,
        padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 120, child: ItemIcon(w, size: 120)),
            const SizedBox(height: 10),
            Text(w.hint, textAlign: TextAlign.center, style: HUi.body(17)),
            const SizedBox(height: 16),
            if (owned)
              const HText('UNLOCKED', size: 22, color: HUi.lumen)
            else
              ChunkyButton(
                label: 'UNLOCK · $price ${pearls ? 'PEARLS' : 'LUMEN'}',
                height: 60,
                onTap: () {
                  if (ref.read(descentProgressProvider.notifier).buyWeapon(w)) {
                    HadalAudioEngine.instance.playSfx(HadalSfx.stingerWin);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not enough ${pearls ? 'Pearls' : 'Lumen'}')));
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

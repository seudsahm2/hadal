import 'package:hadal/core/ui/tap_gate.dart';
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
import 'package:hadal/features/descent/ui/save_panels.dart';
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: FitPanel(maxWidth: 720, child: child),
    ),
  );
}

/// Lays a panel out at its natural size inside [maxWidth] and scales it down
/// to fit the screen if it would not: dialogs never scroll.
class FitPanel extends StatelessWidget {
  const FitPanel({super.key, required this.child, this.maxWidth = 720});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final w = c.maxWidth.isFinite
          ? c.maxWidth.clamp(0.0, maxWidth)
          : maxWidth;
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: c.maxHeight, maxWidth: w),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: w, child: child),
          ),
        ),
      );
    },
  );
}

class _CloseX extends StatelessWidget {
  const _CloseX();

  @override
  Widget build(BuildContext context) {
    return HIconButton(
      icon: Icons.close_rounded,
      size: 36,
      onTap: () => Navigator.of(context).pop(),
    );
  }
}

Widget _closable(Widget panel) => Stack(
  clipBehavior: Clip.none,
  children: [
    panel,
    const Positioned(right: 12, top: 10, child: _CloseX()),
  ],
);

// ------------------------------------------------------------ achievements

class AchievementsPanel extends ConsumerStatefulWidget {
  const AchievementsPanel({super.key});

  @override
  ConsumerState<AchievementsPanel> createState() => _AchievementsPanelState();
}

class _AchievementsPanelState extends ConsumerState<AchievementsPanel> {
  static const _perPage = 6;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final all = Achievement.all;
    final pages = (all.length / _perPage).ceil();
    final items = all.skip(_page * _perPage).take(_perPage).toList();
    Widget cell(int i) => Expanded(
      child: i < items.length
          ? _AchievementRow(a: items[i], p: p)
          : const SizedBox.shrink(),
    );
    return _closable(
      RibbonPanel(
        title: 'ACHIEVEMENTS',
        titleSize: 20,
        padding: const EdgeInsets.fromLTRB(16, 30, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                HLabel(
                  '${p.achievementsDone} OF ${all.length} COMPLETE',
                  size: 10,
                ),
                const Spacer(),
                for (var i = 0; i < pages; i++)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HUi.tap();
                      setState(() => _page = i);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: i == _page
                            ? HUi.gold.withValues(alpha: 0.14)
                            : const Color(0x0DFFFFFF),
                        border: Border.all(
                          color: i == _page
                              ? HUi.gold.withValues(alpha: 0.8)
                              : const Color(0x22FFFFFF),
                        ),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: HUi.body(
                          11,
                          color: i == _page ? HUi.gold : HUi.mist,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 3 * 62 + 2 * 8,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Column(
                  key: ValueKey(_page),
                  children: [
                    for (var r = 0; r < 3; r++) ...[
                      if (r > 0) const SizedBox(height: 8),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            cell(r * 2),
                            const SizedBox(width: 8),
                            cell(r * 2 + 1),
                          ],
                        ),
                      ),
                    ],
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
    return HSurface(
      cut: 10,
      accent: done ? HUi.gold : HUi.rim,
      dim: !done,
      selected: done && !claimed,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          Icon(
            done ? Icons.emoji_events_rounded : Icons.emoji_events_outlined,
            size: 24,
            color: done ? HUi.gold : const Color(0xFF55708A),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.display(12.5, color: done ? HUi.white : HUi.mist),
                ),
                const SizedBox(height: 3),
                Text(
                  a.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.body(
                    10.5,
                    color: HUi.mist,
                    weight: FontWeight.w600,
                  ),
                ),
                if (!done) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(1),
                    child: LinearProgressIndicator(
                      value: k,
                      minHeight: 2,
                      backgroundColor: const Color(0x1AFFFFFF),
                      valueColor: const AlwaysStoppedAnimation(HUi.rim),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (done && !claimed)
            GestureDetector(
              onTap: () {
                if (!TapGate.accept()) return;
                final got = ref
                    .read(descentProgressProvider.notifier)
                    .claimAchievement(a.id);
                if (got > 0) {
                  HapticFeedback.mediumImpact();
                  HadalAudioEngine.instance.playSfx(HadalSfx.pickup);
                }
              },
              child: HPill(
                color: HUi.gold,
                filled: true,
                padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'CLAIM  ${a.pearls}',
                      style: HUi.display(12, color: const Color(0xFF231505)),
                    ),
                    const SizedBox(width: 4),
                    const PearlIcon(size: 13),
                  ],
                ),
              ),
            )
          else
            Opacity(
              opacity: claimed ? 0.45 : 0.9,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (claimed)
                    const Icon(Icons.check_rounded, size: 14, color: HUi.lumen),
                  Text('${a.pearls}', style: HUi.display(13)),
                  const SizedBox(width: 3),
                  const PearlIcon(size: 14),
                ],
              ),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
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
            const SizedBox(height: 12),
            const SizedBox(width: 588, child: SaveLine()),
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
        title: 'DAILY GIFT',
        tone: ChunkyTone.gold,
        titleSize: 20,
        padding: const EdgeInsets.fromLTRB(18, 28, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const HLabel(
                  'A NEW GIFT EVERY DAY  ·  DAY 7 IS THE BIG ONE',
                  size: 9.5,
                ),
                const Spacer(),
                HLabel(
                  available ? 'READY TO CLAIM' : 'CLAIMED TODAY',
                  size: 9.5,
                  color: available ? HUi.gold : HUi.lumen,
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 112,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      flex: i == 6 ? 13 : 10,
                      child: _GiftDay(
                        day: i,
                        lumen: DescentProgressController.giftTable[i].$1,
                        pearls: DescentProgressController.giftTable[i].$2,
                        today: i == day,
                        claimed: i < day || (!available && i == day),
                        future: i > day,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_got != null)
              SizedBox(
                height: 48,
                child: Center(
                  child: HText(
                    'DAY ${_got!.day}  ·  +${_got!.lumen > 0 ? '${_got!.lumen} LUMEN' : ''}${_got!.lumen > 0 && _got!.pearls > 0 ? '  ·  ' : ''}${_got!.pearls > 0 ? '${_got!.pearls} PEARLS' : ''}',
                    size: 18,
                    color: HUi.gold,
                  ),
                ),
              )
            else
              ChunkyButton(
                label: available ? 'CLAIM GIFT' : 'COME BACK TOMORROW',
                icon: available
                    ? Icons.card_giftcard_rounded
                    : Icons.schedule_rounded,
                tone: available ? ChunkyTone.gold : ChunkyTone.steel,
                height: 48,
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

class _GiftDay extends StatelessWidget {
  const _GiftDay({
    required this.day,
    required this.lumen,
    required this.pearls,
    required this.today,
    required this.claimed,
    required this.future,
  });
  final int day;
  final int lumen;
  final int pearls;
  final bool today;
  final bool claimed;
  final bool future;

  @override
  Widget build(BuildContext context) {
    final accent = today && !claimed
        ? HUi.gold
        : (claimed ? HUi.lumen : HUi.rim);
    Widget amount(Widget icon, int v) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 16, height: 16, child: Center(child: icon)),
        const SizedBox(width: 4),
        Text(
          '$v',
          style: HUi.display(13, color: future ? HUi.mist : HUi.white),
        ),
      ],
    );
    return HSurface(
      cut: 8,
      accent: accent,
      dim: future || claimed,
      selected: today && !claimed,
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Column(
        children: [
          Text(
            'DAY ${day + 1}',
            style: HUi.body(
              9,
              color: today ? HUi.gold : HUi.mist,
            ).copyWith(letterSpacing: 1.4),
          ),
          const Spacer(),
          if (lumen > 0)
            amount(
              Image.asset(
                'assets/images/lumen_crystal.png',
                height: 16,
                cacheHeight: 48,
              ),
              lumen,
            ),
          if (lumen > 0 && pearls > 0) const SizedBox(height: 4),
          if (pearls > 0) amount(const PearlIcon(size: 12), pearls),
          const Spacer(),
          SizedBox(
            height: 16,
            child: claimed
                ? const Icon(Icons.check_rounded, color: HUi.lumen, size: 16)
                : null,
          ),
        ],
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
    if (_busy || TapGate.busy) return;
    setState(() => _busy = true);
    final ok =
        await TapGate.run(() => RevenueCatService.instance.purchase(id)) ??
        false;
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
    Widget tab(int i, String label, Widget icon) {
      final on = _tab == i;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HUi.tap();
          setState(() => _tab = i);
        },
        child: Container(
          margin: const EdgeInsets.only(right: 18),
          padding: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: on ? HUi.gold : const Color(0x00000000),
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 18, height: 18, child: Center(child: icon)),
              const SizedBox(width: 8),
              Text(
                label,
                style: HUi.body(
                  12,
                  color: on ? HUi.white : HUi.mist,
                ).copyWith(letterSpacing: 2.2),
              ),
            ],
          ),
        ),
      );
    }

    Widget body;
    if (_tab == 0) {
      Widget perk(IconData ic, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(ic, color: HUi.gold, size: 16),
            const SizedBox(width: 10),
            Text(t, style: HUi.body(13.5, weight: FontWeight.w600)),
          ],
        ),
      );
      body = SizedBox(
        height: 210,
        child: Row(
          children: [
            Container(
              width: 170,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    HUi.gold.withValues(alpha: 0.16),
                    HUi.gold.withValues(alpha: 0),
                  ],
                ),
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                size: 90,
                color: HUi.gold,
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const HLabel('HADAL PREMIUM', size: 10, color: HUi.gold),
                  const SizedBox(height: 6),
                  const HText('THE FULL DIVE', size: 26, align: TextAlign.left),
                  const SizedBox(height: 10),
                  perk(Icons.block_rounded, 'No ads, ever'),
                  perk(
                    Icons.blur_circular_rounded,
                    '300 Pearls to start your fleet',
                  ),
                  perk(
                    Icons.all_inclusive_rounded,
                    'One-time purchase, yours for good',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 240,
                    child: ChunkyButton(
                      label: noAds ? 'ACTIVE' : r'UNLOCK  $4.99',
                      tone: noAds ? ChunkyTone.steel : ChunkyTone.gold,
                      icon: noAds ? Icons.check_rounded : null,
                      enabled: !noAds && !_busy,
                      height: 48,
                      onTap: () => _buy(GameConstants.iapNoAdsLicense, () {
                        ref
                            .read(playerProfileProvider.notifier)
                            .applyPurchasedProduct(
                              GameConstants.iapNoAdsLicense,
                            );
                        ctrl.grantPearls(300);
                      }),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      final packs = _tab == 1 ? _pearlPacks : _lumenPacks;
      body = SizedBox(
        height: 210,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var n = 0; n < packs.length; n++) ...[
              if (n > 0) const SizedBox(width: 10),
              Expanded(child: _packCard(packs[n], n, ctrl)),
            ],
          ],
        ),
      );
    }

    return _closable(
      RibbonPanel(
        title: 'STORE',
        titleSize: 20,
        tone: ChunkyTone.gold,
        padding: const EdgeInsets.fromLTRB(18, 28, 18, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                tab(
                  0,
                  'PREMIUM',
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: HUi.gold,
                    size: 17,
                  ),
                ),
                tab(1, 'PEARLS', const PearlIcon(size: 14)),
                tab(
                  2,
                  'LUMEN',
                  Image.asset(
                    'assets/images/lumen_crystal.png',
                    height: 18,
                    cacheHeight: 54,
                  ),
                ),
              ],
            ),
            Container(height: 1, color: const Color(0x14FFFFFF)),
            const SizedBox(height: 14),
            body,
            const SizedBox(height: 10),
            Text(
              'Purchases are processed securely by Google Play.',
              style: HUi.body(10, color: HUi.mist, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _packCard(_Pack pk, int n, DescentProgressController ctrl) {
    final best = pk.tag == 'BEST VALUE';
    final accent = best ? HUi.gold : (pk.tag != null ? HUi.violet : HUi.rim);
    final amount = pk.amount >= 1000
        ? '${(pk.amount / 1000).toStringAsFixed(0)}K'
        : '${pk.amount}';
    return HSurface(
      cut: 12,
      accent: accent,
      selected: best,
      onTap: () => _buy(
        pk.id,
        () => pk.pearls
            ? ctrl.grantPearls(pk.amount)
            : ctrl.grantLumen(pk.amount),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 22,
            width: double.infinity,
            child: pk.tag == null
                ? null
                : ColoredBox(
                    color: accent.withValues(alpha: 0.16),
                    child: Center(
                      child: Text(
                        pk.tag!,
                        style: HUi.body(
                          9,
                          color: accent,
                        ).copyWith(letterSpacing: 1.8),
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: Center(
              child: pk.pearls
                  ? PearlIcon(size: 28.0 + n * 7)
                  : Image.asset(
                      'assets/images/lumen_crystal.png',
                      height: 38.0 + n * 9,
                      cacheHeight: 200,
                    ),
            ),
          ),
          Text(amount, style: HUi.display(24)),
          Text(
            pk.pearls ? 'PEARLS' : 'LUMEN',
            style: HUi.body(9.5, color: HUi.mist).copyWith(letterSpacing: 2),
          ),
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: best ? HUi.gold : const Color(0x14FFFFFF),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: best ? HUi.gold : const Color(0x33FFFFFF),
              ),
            ),
            child: Text(
              pk.price,
              style: HUi.display(
                14,
                color: best ? const Color(0xFF231505) : HUi.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- arsenal

/// Power-up guide (v3 power-ups are pickup-only: no shop). What each does,
/// how to beat it, and where in the pack it tends to drop.
class PowerUpGuideScreen extends ConsumerStatefulWidget {
  const PowerUpGuideScreen({super.key});

  @override
  ConsumerState<PowerUpGuideScreen> createState() => _PowerUpGuideState();
}

class _PowerUpGuideState extends ConsumerState<PowerUpGuideScreen> {
  PowerUp _sel = PowerUp.values.first;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final all = PowerUp.values;
    final cols = (all.length / 2).ceil();
    Widget row(int start) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = start; i < start + cols; i++) ...[
            if (i > start) const SizedBox(width: 10),
            Expanded(
              child: i < all.length
                  ? _PowerUpTile(
                      w: all[i],
                      selected: all[i] == _sel,
                      onTap: () => setState(() => _sel = all[i]),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'POWER-UPS',
                subtitle:
                    'Grab orbs on the track. The further back you are, the stronger the pick-up.',
                trailing: CurrencyBar(progress: p),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 11,
                        child: Column(
                          children: [
                            row(0),
                            const SizedBox(height: 10),
                            row(cols),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 9,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: _PowerUpInfo(key: ValueKey(_sel), w: _sel),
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
  const _PowerUpTile({
    required this.w,
    required this.selected,
    required this.onTap,
  });
  final PowerUp w;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = ItemIcon.colorOf(w);
    return HSurface(
      cut: 12,
      accent: selected ? c : HUi.rim,
      selected: selected,
      dim: !selected,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Column(
        children: [
          Expanded(child: Center(child: ItemIcon(w, size: 46))),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              w.label.toUpperCase(),
              maxLines: 1,
              textAlign: TextAlign.center,
              style: HUi.body(
                9.5,
                color: selected ? HUi.white : HUi.mist,
              ).copyWith(letterSpacing: 1.0),
            ),
          ),
        ],
      ),
    );
  }
}

class _PowerUpInfo extends StatelessWidget {
  const _PowerUpInfo({super.key, required this.w});
  final PowerUp w;

  @override
  Widget build(BuildContext context) {
    final c = ItemIcon.colorOf(w);
    Widget section(String label, String text) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HLabel(label, size: 9.5),
          const SizedBox(height: 4),
          Text(
            text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: HUi.body(12.5, weight: FontWeight.w600),
          ),
        ],
      ),
    );
    return HSurface(
      cut: 14,
      accent: c,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(width: 56, height: 56, child: ItemIcon(w, size: 56)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HLabel(w.role.name, size: 9.5, color: c),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: HText(w.label, size: 20, align: TextAlign.left),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.only(top: 12),
            color: const Color(0x17FFFFFF),
          ),
          section('WHAT IT DOES', w.hint),
          section('HOW TO BEAT IT', _counterOf(w)),
          const Spacer(),
          Row(
            children: [
              const Icon(Icons.insights_rounded, size: 14, color: HUi.teal),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _whenOf(w),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.body(11, color: HUi.teal),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

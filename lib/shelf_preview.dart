// Standalone race for device timing. Build with HADAL_SHELF_PREVIEW=1.
import 'dart:ui' show FrameTiming, FramePhase;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/combat_marks.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/shelf_account.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await HadalStorageService.instance.init();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final frames = <FrameTiming>[];
  WidgetsBinding.instance.addTimingsCallback((batch) {
    frames.addAll(batch);
    if (frames.length < 240) return;
    final build = frames.map((f) => f.buildDuration.inMicroseconds).toList()
      ..sort();
    final raster = frames.map((f) => f.rasterDuration.inMicroseconds).toList()
      ..sort();
    final p = (frames.length * 0.95).floor();
    final elapsed =
        frames.last.timestampInMicroseconds(FramePhase.buildStart) -
        frames.first.timestampInMicroseconds(FramePhase.buildStart);
    debugPrint(
      'SHELF_FPS ${((frames.length - 1) * 1e6 / elapsed).toStringAsFixed(1)} UI95 ${build[p]}us Raster95 ${raster[p]}us',
    );
    frames.clear();
  });
  runApp(
    const ProviderScope(
      child: MaterialApp(debugShowCheckedModeBanner: false, home: ShelfDock()),
    ),
  );
}

/// The isolated preview stays idle until the pilot starts a run.
class ShelfDock extends StatefulWidget {
  const ShelfDock({super.key, this.connectAccount});
  final Future<ShelfIdentity> Function()? connectAccount;
  @override
  State<ShelfDock> createState() => _ShelfDockState();
}

class _ShelfDockState extends State<ShelfDock> {
  int laps = 1;
  ShipSpec ship = ShipSpec.all.first;
  static const mint = Color(0xff89fadd);
  ShelfIdentity? _account;
  bool _busy = false;
  Future<void> _connect() async {
    if (_busy) return;
    setState(() => _busy = true);
    ShelfIdentity result;
    try {
      result = await (widget.connectAccount ?? ShelfAccount.instance.connect)();
    } catch (_) {
      result = ShelfIdentity.unavailable;
    }
    if (!mounted) return;
    setState(() {
      _account = result;
      _busy = false;
    });
    final message = switch (result) {
      ShelfIdentity.guest => 'Guest profile verified.',
      ShelfIdentity.linked => 'Profile verified.',
      ShelfIdentity.disabled =>
        'Guest access is disabled. Offline play is available.',
      ShelfIdentity.rateLimited => 'Too many attempts. Try again later.',
      ShelfIdentity.unavailable =>
        'Could not verify your profile. You can still race offline.',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _multiplayer() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final practice = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ShelfBattleScreen()),
    );
    if (mounted && practice == true) _launch();
  }

  void _launch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DescentRaceScreen(
          preview: true,
          config: RaceConfig(
            seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
            laps: laps,
            setups: [
              RacerSetup(
                pilot: PilotSpec.nami,
                callsign: 'YOU',
                isHuman: true,
                loadout: ShipLoadout.of(ship),
              ),
              const RacerSetup(
                pilot: PilotSpec.ozias,
                callsign: 'HALE',
                botTier: 2,
              ),
              const RacerSetup(
                pilot: PilotSpec.varga,
                callsign: 'ROW',
                botTier: 2,
              ),
              const RacerSetup(
                pilot: PilotSpec.wick,
                callsign: 'OSEI',
                botTier: 3,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 350;
    final special = ship.special;
    const micro = TextStyle(
      color: mint,
      letterSpacing: 2,
      fontWeight: FontWeight.w800,
      fontSize: 11,
    );
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-.5, -.36),
            radius: .98,
            colors: [Color(0xff165974), Color(0xff07283c), Color(0xff031322)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: compact ? 8 : 16,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.waves_rounded, color: mint, size: 24),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text('SUNLIT VORTEX SHELF', style: micro),
                      ),
                    ),
                    if (widget.connectAccount != null ||
                        HadalSupabaseClient.instance.isConfigured)
                      TextButton.icon(
                        onPressed: _busy ? null : _connect,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: mint,
                        ),
                        icon: Icon(
                          _account == ShelfIdentity.guest ||
                                  _account == ShelfIdentity.linked
                              ? Icons.verified_user_outlined
                              : Icons.person_outline_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _busy
                              ? 'Checking…'
                              : switch (_account) {
                                  null => 'Guest sign-in',
                                  ShelfIdentity.guest => 'Guest verified',
                                  ShelfIdentity.linked => 'Pilot verified',
                                  _ => 'Retry sign-in',
                                },
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Semantics(
                      label: 'Race laps',
                      button: true,
                      child: InkWell(
                        onTap: () => setState(() => laps = laps % 3 + 1),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 6,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.loop_rounded,
                                size: 16,
                                color: mint,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                laps == 1 ? '1 LAP' : '$laps LAPS',
                                style: micro,
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: mint,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Image.asset(
                            'assets/images/${ship.sprite}',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(ship.code, style: micro),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ship.name,
                                style: TextStyle(
                                  fontSize: compact ? 22 : 30,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            SizedBox(height: compact ? 5 : 12),
                            Row(
                              children: [
                                RawImage(
                                  image: CombatMarks.image(special),
                                  width: 32,
                                  height: 32,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    special.name,
                                    style: micro.copyWith(letterSpacing: 1),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              special.text,
                              style: TextStyle(
                                color: const Color(0xffc3dee8),
                                fontSize: compact ? 11 : 13,
                                height: 1.28,
                              ),
                            ),
                            SizedBox(height: compact ? 5 : 12),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                children: [
                                  FilledButton.icon(
                                    onPressed: _launch,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: mint,
                                      foregroundColor: const Color(0xff041d2d),
                                    ),
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: const Text(
                                      'START RACE',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  OutlinedButton.icon(
                                    onPressed: _busy ? null : _multiplayer,
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: mint),
                                      foregroundColor: mint,
                                      backgroundColor: const Color(0x44001d2b),
                                    ),
                                    icon: const Icon(Icons.groups_rounded),
                                    label: const Text(
                                      'MULTIPLAYER',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: compact ? 52 : 70,
                  child: Row(
                    children: [
                      for (final hull in ShipSpec.all)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: hull == ship,
                            label: hull.fullName,
                            child: InkWell(
                              onTap: () => setState(() => ship = hull),
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: hull == ship
                                      ? const Color(0x2522deb7)
                                      : const Color(0x0cffffff),
                                  border: Border(
                                    bottom: BorderSide(
                                      width: 2,
                                      color: hull == ship
                                          ? mint
                                          : Colors.white24,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Image.asset(
                                        'assets/images/${hull.sprite}',
                                        cacheWidth: 144,
                                      ),
                                    ),
                                    Text(
                                      hull.code,
                                      style: micro.copyWith(
                                        color: hull == ship
                                            ? mint
                                            : Colors.white70,
                                        letterSpacing: .6,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
      ),
    );
  }
}

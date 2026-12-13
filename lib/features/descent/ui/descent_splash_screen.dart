import 'dart:async';

import 'package:hadal/app/router.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Opening screen: logo, title, loading bar with tips (UI redesign).
class DescentSplashScreen extends StatefulWidget {
  const DescentSplashScreen({super.key});

  @override
  State<DescentSplashScreen> createState() => _DescentSplashScreenState();
}

class _DescentSplashScreenState extends State<DescentSplashScreen> {
  static const _tips = [
    'Ride right behind a rival to charge your boost.',
    'Tap BOOST just before "DIVE!" for a perfect launch.',
    'Skim glowing crystals — but don\'t touch the rock.',
    'Hide in kelp to shake off seeking Swarm bolts.',
  ];
  late final String _tip = _tips[DateTime.now().second % _tips.length];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.descentHome);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
            child: Row(
              children: [
                Expanded(
                  child: Center(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.elasticOut,
                      builder: (_, k, child) =>
                          Transform.scale(scale: k, child: child),
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: HUi.gold, width: 4),
                          boxShadow: const [
                            BoxShadow(color: Color(0xAAF59E0B), blurRadius: 40),
                            BoxShadow(
                              color: Color(0xAA000000),
                              blurRadius: 16,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.asset(
                            'assets/images/hadal_logo.jpg',
                            fit: BoxFit.cover,
                            cacheWidth: 480,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const HText(
                        'HADAL',
                        size: 84,
                        stroke: Color(0xFF3B1F00),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFF3C4), HUi.gold, HUi.goldDeep],
                        ),
                      ),
                      const HText('THE LANTERN', size: 24, color: HUi.teal),
                      const SizedBox(height: 28),
                      const _LoadingBar(),
                      const SizedBox(height: 12),
                      Text(
                        _tip,
                        textAlign: TextAlign.center,
                        style: HUi.body(15, color: HUi.mist),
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

class _LoadingBar extends StatelessWidget {
  const _LoadingBar();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 2200),
      curve: Curves.easeInOutCubic,
      builder: (_, k, _) => Column(
        children: [
          Container(
            height: 26,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: HUi.ink,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: HUi.rim, width: 2.5),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: k.clamp(0.04, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFF0B8), HUi.gold, HUi.goldDeep],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          HText('DIVING… ${(k * 100).round()}%', size: 18),
        ],
      ),
    );
  }
}

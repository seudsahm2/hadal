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
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1100),
                      curve: Curves.easeOutCubic,
                      builder: (_, k, child) => Opacity(
                        opacity: k,
                        child: Transform.scale(
                          scale: 0.96 + 0.04 * k,
                          child: child,
                        ),
                      ),
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0x33FFFFFF)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x99000000),
                              blurRadius: 30,
                              offset: Offset(0, 14),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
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
                        size: 72,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFF4D6), HUi.gold, HUi.goldDeep],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const HLabel('THE LANTERN', size: 12, color: HUi.teal),
                      const SizedBox(height: 34),
                      const SizedBox(width: 300, child: _LoadingBar()),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: 340,
                        child: Text(
                          _tip,
                          textAlign: TextAlign.center,
                          style: HUi.body(
                            12,
                            color: HUi.mist,
                            weight: FontWeight.w600,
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
            height: 2,
            color: const Color(0x1FFFFFFF),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: k.clamp(0.02, 1.0),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [HUi.goldDeep, HUi.gold]),
                    boxShadow: [
                      BoxShadow(color: Color(0x66F2C873), blurRadius: 6),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const HLabel('DESCENDING', size: 9.5),
              const Spacer(),
              Text(
                '${(k * 100).round()}%',
                style: HUi.body(
                  10,
                  color: HUi.mist,
                ).copyWith(letterSpacing: 1.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
